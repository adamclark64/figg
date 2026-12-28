import AVFoundation
import AppKit
import Combine
import FiggAudio
import FiggConfig
import FiggDictation
import FiggMeetingApps
import FiggStore
import FiggTranscription
import SwiftUI

/// System-wide dictation: hold the shortcut key in any app, speak, release.
/// The words are transcribed on this Mac and typed where the cursor is; the
/// clipboard is never touched. Every dictation is kept in the history so its
/// text can be copied when it did not land in the right place.
@MainActor
final class DictationController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case listening
        case transcribing
        /// Finished: the text, and what happened to it.
        case done(DictationOutcome)
        /// A short note shown in the panel, e.g. why nothing was inserted.
        case note(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var history: [Dictation] = []
    /// What has been heard so far, updated about once a second while
    /// listening, then the final text.
    @Published private(set) var liveText = ""
    /// The app that was in front when the key went down: where the text goes.
    @Published private(set) var target: NSRunningApplication?
    /// The pointer is over the panel, so it stays up.
    /// A tap locked recording on; the next press of the key finishes.
    @Published private(set) var handsFree = false
    @Published var hovering = false

    private let store: Store
    private let transcriber: any Transcriber
    private let settings: AppSettings
    private let capture = DictationCapture()
    private let sounds = DictationSounds()
    /// Seconds at the start of this recording to silence: how long the
    /// start cue played into it can be heard. Zero when none played.
    private var startCueSeconds = 0.0
    private var holdToTalk = HoldToTalk(key: .fn)
    private var monitors: [Any] = []
    private var pasteLastHotKey: HotKey?
    private var configWatch: AnyCancellable?
    private var pill: DictationPill?
    private var hideTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    private var historyWindow: NSWindow?
    private var capturing = false
    /// Key events are ignored until then: while and just after figg types.
    private var ignoreKeysUntil = Date.distantPast
    /// Keeps Return from reaching the app before the text has.
    private let keyHold = KeyHold()
    /// Longest Return waits for a transcription. Past this something is
    /// stuck, and a key that does nothing is worse than a split message.
    private static let longestHold = Duration.seconds(20)
    /// Between the last typed character and a waiting key: web-view apps
    /// update their text a moment after the key event.
    private static let settle = Duration.milliseconds(60)
    /// Bumped by Esc, so a transcription already running does not type.
    private var generation = 0
    /// Bumped by every start. A dictation still being transcribed when the
    /// next one starts types its text but leaves the panel alone.
    private var session = 0
    /// The live preview's settled part: how many samples of this recording
    /// it covers, and its words (see `DictationPreview`).
    private var settledSamples = 0
    private var settledWords: [String] = []
    /// Words just added to the list by a correction, while the panel says so
    /// and offers Undo.
    @Published private(set) var learned: [WordFix] = []
    /// Corrections the user undid: not learned again until figg restarts.
    private var refused: Set<WordFix> = []
    private let corrections = CorrectionWatcher()

    init(store: Store, transcriber: any Transcriber, settings: AppSettings) {
        self.store = store
        self.transcriber = transcriber
        self.settings = settings
        reloadHistory()
        // Without the word list: it is read when text is prepared, and a word
        // added must not rebuild the key monitors.
        configWatch = settings.$config.map { config -> FiggConfig.Dictation in
            var d = config.dictation
            d.words = []
            return d
        }.removeDuplicates().sink { [weak self] d in
            Task { @MainActor in self?.apply(d) }
        }
    }

    var level: Float { capture.level }

    // MARK: Turning on and off

    private func apply(_ config: FiggConfig.Dictation) {
        removeMonitors()
        pasteLastHotKey = nil
        guard config.enabled else { return }
        if let combo = KeyCombo(setting: config.pasteLastShortcut) {
            let hotKey = HotKey(combo) { [weak self] in
                MainActor.assumeIsolated { self?.pasteLast() }
            }
            NSLog("figg dictation: paste-last shortcut %@ %@", combo.label, hotKey.registered ? "registered" : "refused by macOS")
            pasteLastHotKey = hotKey.registered ? hotKey : nil
        }
        // Without Accessibility the global monitor hears nothing; macOS's own
        // prompt adds figg to the list (shown once per app).
        holdToTalk = HoldToTalk(key: HoldKey(setting: config.key))
        // Global monitors see other apps' events; they need Accessibility.
        // Local monitors cover figg's own windows.
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
            return e
        }) { monitors.append(local) }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        if capturing { cancel() }
    }

    // MARK: Keys

    private func handle(_ event: NSEvent) {
        // The keystrokes figg types, and anything macOS sends while it types
        // (it can re-send a still-held modifier), are not the user's.
        if let cg = event.cgEvent, KeyHold.isOwn(cg) { return }
        if Date() < ignoreKeysUntil { return }
        let result: HoldToTalk.Event?
        // Once words are in, another key no longer means "this was a
        // shortcut": it must not throw away what was said.
        let heardSpeech = capturing && !liveText.isEmpty
        switch event.type {
        case .flagsChanged:
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isFn = holdToTalk.key == .fn
            // Right Option shares .option with Left Option; the key code says
            // which one changed, so .option is not counted as "other" for it.
            let keyIsDown = flags.contains(isFn ? .function : .option)
            let others = flags.intersection([.shift, .control, .option, .command]).subtracting(isFn ? [] : .option)
            result = holdToTalk.flagsChanged(
                keyCode: event.keyCode, keyIsDown: keyIsDown, otherModifiers: !others.isEmpty,
                heardSpeech: heardSpeech, now: Self.time(of: event))
        case .keyDown:
            result = holdToTalk.keyDown(keyCode: event.keyCode, heardSpeech: heardSpeech)
            // Esc after the key is up: drop a dictation still being
            // transcribed, or just close the panel.
            if result == nil, event.keyCode == HoldToTalk.escapeKeyCode { dismiss() }
        default:
            result = nil
        }
        if let result { NSLog("figg dictation: key event %@ (phase %@)", "\(result)", "\(phase)") }
        switch result {
        case .start: start()
        case .handsFree: handsFree = true
        case .stop: stop()
        case .cancel: cancel()
        case nil: break
        }
    }

    /// When the key event happened, not when figg got to it. Starting the
    /// mic can hold the main thread for half a second or more; the release
    /// of a quick tap is then handled late, and timed by the clock it would
    /// read as a long hold that recorded nothing (the panel opened and shut
    /// at once).
    private static func time(of event: NSEvent) -> Date {
        Date(timeIntervalSinceNow: event.timestamp - ProcessInfo.processInfo.systemUptime)
    }

    // MARK: Recording

    private func start() {
        guard !capturing else { return }
        guard AVCaptureAuthorized.mic else {
            askForPermissionsOnce()
            _ = holdToTalk.cancel()
            show(.note("figg needs microphone access to dictate"))
            return
        }
        do {
            try capture.start()
            capturing = true
            corrections.stop()
            session += 1
            handsFree = false
            target = NSWorkspace.shared.frontmostApplication
            liveText = ""
            settledSamples = 0
            settledWords = []
            // After the mic is on, so the first word is never lost; the
            // cue's own moment is silenced in `heard`.
            startCueSeconds = play(.start)?.muteSeconds ?? 0
            show(.listening)
            startLivePreview()
        } catch {
            _ = holdToTalk.cancel()
            show(.note("Could not start the microphone"))
        }
    }

    /// Transcribes what has been heard about once a second, so the words
    /// appear while the user speaks. Parakeet takes a fraction of a second
    /// for a few seconds of audio; one pass at a time. A long dictation is
    /// settled piece by piece (`DictationPreview`), so every word stays in
    /// the panel and a pass never grows.
    private func startLivePreview() {
        liveTask?.cancel()
        liveTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(700))
                guard let self, self.capturing, await self.transcriber.isDownloaded() else { continue }
                let all = self.heard(self.capture.snapshot())
                // Urgent, so no pass is stuck behind meeting chunks. Stop,
                // Esc and a new start cancel this task, which drops a pass
                // still waiting.
                if let cut = DictationPreview.settlePoint(all, from: self.settledSamples) {
                    let older = Array(all[self.settledSamples..<cut])
                    var words: [String] = []
                    if !SilenceGate.isSilent(older) {
                        guard let segments = try? await self.transcriber.transcribe(samples: older, urgent: true),
                              !Task.isCancelled, self.capturing else { continue }
                        words = segments.compactMap { TranscriptCleaner.clean($0.text) }
                    }
                    self.settledWords += words
                    self.settledSamples = cut
                }
                var words = self.settledWords
                let open = Array(all[min(self.settledSamples, all.count)...])
                if open.count > 8_000, !SilenceGate.isSilent(open) {
                    guard let segments = try? await self.transcriber.transcribe(samples: open, urgent: true),
                          !Task.isCancelled, self.capturing else { continue }
                    words += segments.compactMap { TranscriptCleaner.clean($0.text) }
                }
                guard !words.isEmpty else { continue }
                // The panel shows one run of text; breaks appear when typed.
                self.liveText = DictationText.singleLine(DictationText.prepare(
                    words,
                    spokenPunctuation: self.settings.config.dictation.spokenPunctuation,
                    removeFillers: self.settings.config.dictation.removeFillers,
                    words: self.customWords))
            }
        }
    }

    private func cancel() {
        guard capturing else {
            if phase == .listening { show(.idle) }
            return
        }
        liveTask?.cancel()
        _ = capture.stop()
        capturing = false
        handsFree = false
        generation += 1
        keyHold.cancelAll()
        play(.cancel)
        show(.idle)
    }

    /// Esc with nothing recording: a dictation still transcribing is dropped
    /// (nothing typed, nothing saved), and the panel closes.
    private func dismiss() {
        guard phase != .idle else { return }
        generation += 1
        keyHold.cancelAll()
        show(.idle)
    }

    private func stop() {
        guard capturing else {
            if phase == .listening { show(.idle) }
            return
        }
        // First, so a Return pressed right after the key is caught.
        let held = keyHold.begin()
        let stoppedIn = NSWorkspace.shared.frontmostApplication?.processIdentifier
        liveTask?.cancel()
        let raw = capture.stop()
        let samples = heard(raw)
        capturing = false
        handsFree = false
        // Numbers only, to tell from the log how often talk starts over the cue.
        let cueSamples = Int(startCueSeconds * 16_000)
        if cueSamples > 0, raw.count > cueSamples {
            let muted = DictationCue.startMute(raw, seconds: startCueSeconds)
            if muted < cueSamples {
                NSLog("figg dictation: speech began over the start sound; silenced %.2f s of %.2f s", Double(muted) / 16_000, startCueSeconds)
            }
        }
        // Under half a second of audio, or silence: nothing was said.
        guard samples.count > 8_000, !SilenceGate.isSilent(samples) else {
            NSLog("figg dictation: dropped %.2f s as too short or silent", Double(samples.count) / 16_000)
            keyHold.finish(held, textWentIn: false)
            play(.cancel)
            show(.idle)
            return
        }
        play(.stop)
        show(.transcribing)
        let run = generation
        let mine = session
        Task {
            let typed = await finish(samples, run: run, session: mine)
            if typed { try? await Task.sleep(for: Self.settle) }
            // Return was meant for the app it was pressed in, not one the
            // user has moved to since.
            let sameApp = NSWorkspace.shared.frontmostApplication?.processIdentifier == stoppedIn
            keyHold.finish(held, textWentIn: typed && sameApp)
        }
        Task {
            try? await Task.sleep(for: Self.longestHold)
            keyHold.finish(held, textWentIn: false)
        }
    }

    /// Transcribes and types one dictation. `session` is the dictation's
    /// own number: once a newer one has started the panel is the newer
    /// one's, so this one only types and saves. Returns whether the text
    /// went into the app.
    private func finish(_ samples: [Float], run: Int, session: Int) async -> Bool {
        guard await transcriber.isDownloaded() else {
            if session == self.session { show(.note("Download the speech model in figg first")) }
            return false
        }
        let segments: [TranscriptSegment]
        do {
            // Ahead of any meeting chunks waiting for the model.
            segments = try await transcriber.transcribe(samples: samples, urgent: true)
        } catch {
            if session == self.session { show(.note("Could not transcribe: \(error.localizedDescription)")) }
            return false
        }
        let (_, element) = TextInserter.focusedField()
        let text = DictationText.prepare(
            segments.compactMap { TranscriptCleaner.clean($0.text) },
            precedingCharacter: TextInserter.precedingCharacter(element),
            spokenPunctuation: settings.config.dictation.spokenPunctuation,
            removeFillers: settings.config.dictation.removeFillers,
            words: customWords)
        guard !text.isEmpty else {
            NSLog("figg dictation: nothing to type from %.1f s of audio", Double(samples.count) / 16_000)
            if session == self.session { show(.idle) }
            return false
        }
        // Esc was pressed while this was transcribing.
        guard run == generation else { return false }
        // A new dictation started while this one was transcribing: still
        // type this one, but leave the panel to the new one.
        let quiet = session != self.session
        if !quiet { liveText = DictationText.singleLine(text).trimmingCharacters(in: .whitespaces) }
        let app = NSWorkspace.shared.frontmostApplication
        let appName = app?.localizedName ?? ""
        let outcome = insert(text, showResult: !quiet)
        NSLog("figg dictation: %@ %d characters into %@", "\(outcome)", text.count, appName)
        let saved = Dictation(text: text.trimmingCharacters(in: .whitespaces), appName: appName, outcome: outcome)
        _ = try? store.addDictation(saved, keep: settings.config.dictation.historyLimit)
        reloadHistory()
        if settings.config.dictation.learnWords, outcome != .notInserted, !capturing, let app {
            corrections.start(typed: text, bundleID: app.bundleIdentifier, pid: app.processIdentifier) { [weak self] in
                self?.learn($0)
            }
        }
        return outcome != .notInserted
    }

    // MARK: Custom words

    private var customWords: CustomWords { CustomWords(knownWords) }

    private var knownWords: [WordFix] {
        settings.config.dictation.words.map { WordFix(heard: $0.heard, write: $0.write) }
    }

    /// Adds the words the user just corrected to the list, and says so.
    private func learn(_ corrected: [WordFix]) {
        guard !capturing, settings.config.dictation.learnWords else { return }
        let known = knownWords
        let new = corrected.filter {
            !refused.contains($0) && !known.contains($0)
                && WordLearning.isWorthLearning($0, known: known, isWord: Self.isDictionaryWord)
        }
        guard !new.isEmpty else { return }
        beforeLearning = settings.config.dictation.words
        for fix in new { settings.config.dictation.setWord(heard: fix.heard, write: fix.write) }
        NSLog("figg dictation: learned %d corrected word(s)", new.count)
        liveText = ""
        let list = new.map { "\"\($0.heard)\" is now \"\($0.write)\"" }.joined(separator: ", ")
        show(.note("Got it: \(list)"), learned: new)
    }

    /// The list as it was before the last correction, for Undo.
    private var beforeLearning: [FiggConfig.Dictation.Word] = []

    func undoLearned() {
        guard !learned.isEmpty else { return }
        refused.formUnion(learned)
        settings.config.dictation.words = beforeLearning
        show(.idle)
    }

    /// Checked with macOS's own spelling dictionary, on this Mac.
    private static func isDictionaryWord(_ word: String) -> Bool {
        [word, word.lowercased()].contains {
            NSSpellChecker.shared.checkSpelling(of: $0, startingAt: 0).location == NSNotFound
        }
    }

    /// Inserts and shows the result in the panel.
    @discardableResult
    private func insert(_ text: String, showResult: Bool = true) -> DictationOutcome {
        ignoreKeysUntil = .distantFuture
        keyHold.setTyping(true)
        let result = TextInserter.insert(text)
        ignoreKeysUntil = Date().addingTimeInterval(0.4)
        // Keys pressed while figg typed go on once the app has caught up.
        Task {
            try? await Task.sleep(for: Self.settle)
            keyHold.setTyping(false)
            keyHold.passOn()
        }
        let outcome: DictationOutcome
        let shown: Phase
        switch result {
        // Text is in: the panel goes straight away.
        case .inserted: (outcome, shown) = (.inserted, .idle)
        case .typed: (outcome, shown) = (.typed, .idle)
        case .notInserted(let reason):
            (outcome, shown) = (.notInserted, .note(Self.message(for: reason)))
            if reason == .noPermission { askForPermissionsOnce() }
        }
        if showResult { show(shown) }
        return outcome
    }

    // MARK: Sounds

    /// Plays a cue when sounds are on. Returns the sound it played.
    @discardableResult
    private func play(_ cue: DictationCue) -> DictationSound? {
        let config = settings.config.dictation
        guard config.sounds, config.soundVolume > 0,
              let sound = cue.sound(setting: Self.soundSetting(cue, config)) else { return nil }
        sounds.play(sound, volume: cue.volume(setting: config.soundVolume))
        return sound
    }

    /// Plays a cue with the current Settings choices, for trying them out
    /// (even with sounds turned off).
    func preview(_ cue: DictationCue) {
        let config = settings.config.dictation
        guard let sound = cue.sound(setting: Self.soundSetting(cue, config)) else { return }
        sounds.play(sound, volume: cue.volume(setting: config.soundVolume))
    }

    static func soundSetting(_ cue: DictationCue, _ config: FiggConfig.Dictation) -> String {
        switch cue {
        case .start: return config.startSound
        case .stop: return config.stopSound
        case .cancel: return config.cancelSound
        }
    }

    /// The mic samples with the start cue silenced, so a speaker playing it
    /// is never transcribed as speech.
    private func heard(_ samples: [Float]) -> [Float] {
        DictationCue.silencingStart(samples, seconds: startCueSeconds)
    }

    // MARK: Actions (the panel's menu)

    /// Types the latest dictation again where the cursor is now. The panel
    /// never takes focus, so this goes to the app the user is in.
    func insertLast() {
        guard let last = history.first else { return }
        target = NSWorkspace.shared.frontmostApplication
        liveText = DictationText.singleLine(last.text)
        insert(" " + last.text)
    }

    /// The paste-last shortcut: types the latest dictation again. Waits for
    /// the shortcut's own keys to come up first, so they cannot combine with
    /// the typed text (⌘ held while typing "a" would select all).
    func pasteLast() {
        NSLog("figg dictation: paste-last shortcut (%d in history)", history.count)
        guard !capturing else { return }
        guard !history.isEmpty else {
            show(.note("No dictation yet. Hold \(shortcutLabel) to dictate."))
            return
        }
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(1.5)
            while !NSEvent.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(20))
            }
            insertLast()
        }
    }

    var pasteLastLabel: String? { KeyCombo(setting: settings.config.dictation.pasteLastShortcut)?.label }

    func copyLast() {
        guard let last = history.first else { return }
        copy(last)
        show(.note("Copied"))
    }

    func showHistory() {
        if historyWindow == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered, defer: false)
            w.title = "Dictation History"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: DictationHistoryView(controller: self).environmentObject(settings))
            w.center()
            historyWindow = w
        }
        reloadHistory()
        historyWindow?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func showSettings() { SettingsWindow.open(tab: .dictation) }

    private var askedForPermissions = false

    /// Opens Settings > Permissions, once per launch, instead of firing a
    /// macOS prompt from inside dictation.
    private func askForPermissionsOnce() {
        guard !askedForPermissions else { return }
        askedForPermissions = true
        PermissionCenter.open()
    }

    var shortcutLabel: String { HoldKey(setting: settings.config.dictation.key).label }

    static func message(for reason: NotInsertedReason) -> String {
        switch reason {
        case .passwordField: return "Not typed into a password field. Saved in Dictation History."
        case .noPermission: return "figg needs Accessibility to type. Saved in Dictation History. Fix it in Settings > Permissions."
        case .noFocusedApp: return "No text field in front. Saved in Dictation History."
        }
    }

    // MARK: History

    func reloadHistory() {
        history = (try? store.recentDictations(limit: max(settings.config.dictation.historyLimit, 1))) ?? []
    }

    /// Copies one past dictation, only when the user asks.
    func copy(_ dictation: Dictation) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(dictation.text, forType: .string)
    }

    func delete(_ dictation: Dictation) {
        guard let id = dictation.id else { return }
        try? store.deleteDictation(id: id)
        reloadHistory()
    }

    func clearHistory() {
        try? store.clearDictations()
        reloadHistory()
    }

    // MARK: Pill

    private func show(_ phase: Phase, learned: [WordFix] = []) {
        self.phase = phase
        self.learned = learned
        hideTask?.cancel()
        if phase == .idle {
            pill?.hide()
            hovering = false
            return
        }
        if pill == nil { pill = DictationPill(controller: self) }
        pill?.show()
        scheduleHide()
    }

    /// A finished dictation or a note stays up a few seconds so its menu
    /// can be used, then goes. The pointer keeps it up only if it moved after
    /// the panel appeared: the panel often lands right where the mouse was
    /// resting (over the text box being typed into).
    private func scheduleHide() {
        hideTask?.cancel()
        switch phase {
        case .done, .note: break
        default: return
        }
        let restingAt = NSEvent.mouseLocation
        // Time to read what was learned and reach Undo.
        let stay = learned.isEmpty ? 3 : 7
        hideTask = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(stay))
                guard !Task.isCancelled, let self else { return }
                let usingIt = self.hovering && NSEvent.mouseLocation != restingAt
                if !usingIt { break }
            }
            self?.show(.idle)
        }
    }
}

/// Whether figg may already use the mic, without prompting.
enum AVCaptureAuthorized {
    static var mic: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
}
