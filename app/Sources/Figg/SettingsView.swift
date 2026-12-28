import FiggConfig
import FiggNotes
import FiggStore
import FiggMeetingApps
import FiggDictation
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var window = SettingsWindow.shared

    var body: some View {
        VStack(alignment: .leading) {
            if let error = settings.loadError {
                Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            tabs
            HStack {
                Text("Saved to \(settings.configURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Show config.yaml") { settings.revealConfig() }.controlSize(.small)
                Button("Reload") { settings.reload() }.controlSize(.small)
            }
        }
        .frame(width: 540)
        .padding(20)
    }

    private var tabs: some View {
        TabView(selection: $window.tab) {
            PermissionsSettings().tabItem { Label("Permissions", systemImage: "lock.shield") }.tag(SettingsWindow.Tab.permissions)
            AISettings().tabItem { Label("AI", systemImage: "sparkles") }.tag(SettingsWindow.Tab.ai)
            RecordingSettings().tabItem { Label("Recording", systemImage: "waveform") }.tag(SettingsWindow.Tab.recording)
            DictationSettings().tabItem { Label("Dictation", systemImage: "mic") }.tag(SettingsWindow.Tab.dictation)
            SharingSettings().tabItem { Label("Sharing", systemImage: "square.and.arrow.up") }.tag(SettingsWindow.Tab.sharing)
            ClaudeSettings().tabItem { Label("Claude", systemImage: "bubble.left.and.text.bubble.right") }.tag(SettingsWindow.Tab.claude)
        }
    }
}

struct AISettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var model: AppModel

    /// Profiles from config.yaml, plus the current one if it was typed there by hand.
    private var profileChoices: [String] {
        let p = settings.config.aws.profiles
        return p.contains(settings.config.aws.profile) ? p : p + [settings.config.aws.profile]
    }

    private typealias Provider = FiggConfig.LLM.Provider

    private var provider: Provider { settings.config.llm.active }
    private var isBedrock: Bool { provider.kind == Provider.bedrockKind }

    /// Selects by the entry actually in use, so an id in config.yaml that
    /// matches nothing still shows a real choice.
    private var providerID: Binding<String> {
        Binding(get: { provider.id }, set: { settings.config.llm.provider = $0 })
    }

    private var apiKey: Binding<String> {
        let id = provider.id
        return Binding(get: { settings.apiKey(for: id) }, set: { settings.setAPIKey($0, for: id) })
    }

    private var providerFooter: String {
        if isBedrock {
            return "figg calls Claude on AWS Bedrock through the AWS CLI, with the AWS profile you pick here. Bedrock usage is billed to your AWS account. Only text is sent (notes, transcript, questions), never audio."
        }
        let key = provider.id == Provider.openRouter.id ? " Create a key at openrouter.ai/keys." : ""
        return "figg sends your notes, transcript and questions as text to \(provider.name) and whichever model it routes to. Free models may log or train on that text, so think twice before using them for confidential meetings. Audio never leaves your Mac. The API key is stored encrypted on this Mac and unlocked with Touch ID.\(key)"
    }

    private var modelsCaption: String {
        if isBedrock {
            return "Bedrock inference-profile IDs. Haiku is the cheap default; us.anthropic.claude-sonnet-5-5 writes better notes at about 20x the cost."
        }
        if provider.id == Provider.openRouter.id {
            return "openrouter/free picks a free model for you. Any ID from openrouter.ai/models works; free ones end in :free."
        }
        return "Model IDs as \(provider.name) names them."
    }

    var body: some View {
        Form {
            Section {
                Picker("Provider", selection: providerID) {
                    ForEach(settings.config.llm.providers) { Text($0.name).tag($0.id) }
                }
                if isBedrock {
                    Picker("AWS profile", selection: $settings.config.aws.profile) {
                        ForEach(profileChoices, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Region", text: $settings.config.aws.region)
                    Button("Sign in to AWS") { model.runSSOLogin() }
                } else {
                    TextField("Base URL", text: $settings.config.llm.active.baseURL)
                    SecureField("API key", text: apiKey)
                        .disabled(!settings.secretsLoaded)
                    SecretsLockRow()
                }
            } footer: {
                Text(providerFooter).foregroundStyle(.secondary)
            }
            Section("Models") {
                TextField("Notes and chat", text: $settings.config.llm.active.models.notes)
                TextField("Titles (fast)", text: $settings.config.llm.active.models.fast)
                if let shipped = Provider.builtIn(id: provider.id) {
                    Button("Reset to defaults") { settings.config.llm.active.models = shipped.models }
                }
                Text(modelsCaption).settingsCaption()
            }
            Section("Notes") {
                Picker("Default template", selection: $settings.config.notes.template) {
                    ForEach(NoteTemplate.all) { t in Text(t.name).tag(t.id) }
                }
                Text("Shapes the sections Enhance writes. Each meeting can pick its own template in the meeting view.")
                    .settingsCaption()
                Picker("Open meetings on", selection: $settings.config.notes.defaultTab) {
                    Text("Enhanced notes").tag("enhanced")
                    Text("My notes").tag("mine")
                }
                Text("With Enhanced notes, a meeting that has no enhanced notes yet, or is recording, still opens on your own notes.")
                    .settingsCaption()
            }
        }
    }
}

struct RecordingSettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Picker("Theme", selection: $settings.config.appearance.theme) {
                Text("fig (warm paper)").tag("fig")
                Text("System").tag("system")
            }
            Toggle("Offer to record when a meeting app uses the mic", isOn: $settings.config.detection.enabled)
            Text("Works with any app (Zoom, Teams, Meet in a browser, Slack huddles). Dictation apps like FluidVoice and Wispr Flow are ignored; add others under detection.ignore_apps in config.yaml.")
                .settingsCaption()
            Toggle("Stop recording when the meeting ends", isOn: $settings.config.detection.autoStop)
                .disabled(!settings.config.detection.enabled)
            Text("When the meeting app lets go of the mic, figg counts down 15 seconds, then stops and writes the notes. Click Keep recording to carry on. Off, figg only asks. Leave it off if your meeting app lets go of the mic when you mute. ⌃⌥⌘R stops a recording from any app at any time.")
                .settingsCaption()
            Toggle("Use your calendar (titles, attendees, pre-meeting brief)", isOn: $settings.config.calendar.enabled)
            Text("Read-only and local: figg titles new recordings after the current event, suggests attendee names for speakers, and can brief you before a meeting from past notes. macOS asks for Calendar access the first time.")
                .settingsCaption()
            Toggle("Show a floating widget while recording in another app", isOn: $settings.config.recording.widget)
            Text("A small pill on the edge of the screen shows that figg is listening while you are in the meeting app. Click the fig to return to the note or the camera to copy a screenshot; drag it anywhere.")
                .settingsCaption()
            Toggle("Keep audio after transcription", isOn: $settings.config.recording.keepAudio)
            Text("Off by default. When on, audio chunks are kept under ~/Library/Application Support/figg/meetings.")
                .settingsCaption()
            Toggle("Use the Mac's microphone with AirPods and other Bluetooth headsets", isOn: $settings.config.recording.preferBuiltInMic)
            Text("A Bluetooth headset's mic records in a low-quality call mode. With headphones on, the Mac's own mic hears only you, so figg records you from it instead. Not used when the lid is closed or the Mac has no microphone.")
                .settingsCaption()
            Section("Speech engine") {
                Picker("Speech engine", selection: $settings.config.transcription.engine) {
                    Text("Parakeet (Nvidia, recommended)").tag("parakeet")
                    Text("Whisper").tag("whisper")
                }
                // Parakeet has no model or language to choose.
                if settings.config.transcription.engine == "whisper" {
                    TextField("Whisper model", text: $settings.config.transcription.model)
                    TextField("Language", text: $settings.config.transcription.language)
                    Text("Language is a code like `en`, or empty to detect it. Smaller models (e.g. `small.en`) are faster on older Macs.")
                        .settingsCaption()
                }
                Text("A change of engine or model takes effect after restarting figg.")
                    .settingsCaption()
            }
            Section("Speakers") {
                Toggle("Tell different speakers apart (Me, Guest 1, Them 2...)", isOn: $settings.config.transcription.separateSpeakers)
                Text("Sorts each side of the call by voice. Use headphones: on laptop speakers your mic also hears the other side, so some of their speech can show up as \"Me\".")
                    .settingsCaption()
                Toggle("Name speakers from the meeting app", isOn: $settings.config.transcription.meetingAppNames)
                MeetingAppNamesStatus(
                    enabled: settings.config.transcription.meetingAppNames || settings.config.transcription.skipMicWhenMuted,
                    separating: settings.config.transcription.separateSpeakers)
                Toggle("Skip my mic while I'm muted in the meeting app", isOn: $settings.config.transcription.skipMicWhenMuted)
                Text("While the meeting app shows you muted, figg leaves what your mic hears out of the transcript, so people talking in the room with you are not written down. It reads the mute state with the same Accessibility permission; nothing leaves this Mac.")
                    .settingsCaption()
                MeetingAppsPicker(apps: $settings.config.transcription.meetingApps)
                    .disabled(!settings.config.transcription.meetingAppNames && !settings.config.transcription.skipMicWhenMuted)
                Text("The apps the two options above may read.")
                    .settingsCaption()
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $settings.config.updates.autoCheck)
                HStack {
                    Button("Check for Updates…") { Task { await model.updates.check(quietly: false) } }
                    UpdateStatusView(updates: model.updates, install: model.installUpdate)
                }
                Text("\(UpdateManager.currentVersion.map { "figg v\($0)" } ?? "figg (dev build)"). Updates come from figg's download site; only an anonymous version check is sent.")
                    .settingsCaption()
            }
        }
    }
}

struct DictationSettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var model: AppModel
    @State private var granted = AccessibilityAccess.isGranted

    var body: some View {
        Form {
            Toggle("Dictate into any app", isOn: $settings.config.dictation.enabled)
            Picker("Hold to talk", selection: $settings.config.dictation.key) {
                Text("Right Option").tag("right_option")
                Text("fn (globe)").tag("fn")
            }
            .disabled(!settings.config.dictation.enabled)
            Text("Hold the key, speak, and let go: figg types what you said where the cursor is. Speech is transcribed on this Mac with the same model as your meetings, and your clipboard is never used. Or tap the key to keep listening hands-free, and tap it again to finish. Esc cancels at any point and types nothing.")
                .settingsCaption()
            if settings.config.dictation.key == "fn" {
                Text("To stop fn also opening emoji or macOS dictation, set System Settings > Keyboard > \"Press 🌐 key to\" to \"Do Nothing\".")
                    .settingsCaption()
            }
            HStack {
                Text(granted ? "Accessibility: allowed" : "Accessibility: not allowed yet").font(.caption)
                if !granted {
                    Button("Fix in Permissions…") { PermissionCenter.open() }
                }
            }
            Text("figg needs Accessibility to notice the key in other apps and to type the text. Password fields are skipped.")
                .settingsCaption()
            Section("Filler words") {
                Toggle("Leave out um, uh and repeated words", isOn: $settings.config.dictation.removeFillers)
                    .disabled(!settings.config.dictation.enabled)
                Text("Drops um, uh, er and hmm, and words said twice by accident (\"the the\", \"did you, did you\"). Words people say twice on purpose, like \"very very\" or \"bye bye\", stay, and so do \"like\" and \"you know\". Runs on this Mac with no model, so it adds no wait.")
                    .settingsCaption()
            }
            Section("Custom words") {
                ForEach(settings.config.dictation.words, id: \.self) { word in
                    HStack {
                        Text("\(word.heard)  →  \(word.write)")
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") {
                            settings.config.dictation.words.removeAll { $0 == word }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Remove \(word.heard)")
                    }
                }
                CustomWordForm()
                Toggle("Learn a word when I correct it", isOn: $settings.config.dictation.learnWords)
                    .disabled(!settings.config.dictation.enabled)
                Text("Names and jargon figg hears wrong, and how to write them. Fix a word figg just typed and it is added here, with an Undo in the panel. To notice that, figg reads that text field for up to a minute after typing, on this Mac, and keeps only the word. Real words are never learned that way (\"fig\" for \"figg\"), so add those here. Learning does not work in terminals, and often not in browsers.")
                    .settingsCaption()
            }
            Section("Spoken punctuation") {
                Toggle("Type marks and line breaks when I say them", isOn: $settings.config.dictation.spokenPunctuation)
                    .disabled(!settings.config.dictation.enabled)
                Text("Say \"comma\", \"period\", \"question mark\", \"new line\" or \"new paragraph\" and figg types the mark or the break, not the words. Also exclamation mark, colon, semicolon, open and close quote, open and close bracket, dash, and a few emoji (\"heart emoji\"). Talking about a mark (\"remove the comma\") stays as words. A new line is typed as a space in terminals and one-line fields.")
                    .settingsCaption()
            }
            Section("Sounds") {
                Toggle("Play a sound when listening starts and stops", isOn: $settings.config.dictation.sounds)
                Group {
                    soundPicker("Start listening", .start, $settings.config.dictation.startSound)
                    soundPicker("About to type", .stop, $settings.config.dictation.stopSound)
                    soundPicker("Cancel", .cancel, $settings.config.dictation.cancelSound)
                    Slider(value: $settings.config.dictation.soundVolume, in: 0...1) { Text("Volume") } onEditingChanged: { editing in
                        if !editing { model.dictation.preview(.start) }
                    }
                }
                .disabled(!settings.config.dictation.sounds)
                Text("Picking a sound plays it. The cancel sound plays a little quieter. They are never picked up as your speech or as call audio: the mic is silenced while the start sound plays, unless you are already talking over it, so a quick one (marked) loses none of what you say.")
                    .settingsCaption()
            }
            Section("Type the last dictation again") {
                LabeledContent("Shortcut") {
                    ShortcutRecorder(setting: $settings.config.dictation.pasteLastShortcut)
                }
                .disabled(!settings.config.dictation.enabled)
                Text("Press it in any app to type your last dictation again where the cursor is, without using the clipboard. It takes those keys from every other app: figg warns about macOS's own shortcuts, but cannot see the ones inside other apps' menus. Clear it (Delete while recording) to turn it off.")
                    .settingsCaption()
            }
            Section("History") {
                Stepper("Keep the last \(settings.config.dictation.historyLimit)", value: $settings.config.dictation.historyLimit, in: 10...2000, step: 50)
                Button("Open Dictation History…") { model.dictation.showHistory() }
                Text("If the text did not land where you wanted, copy it from the history. Only the text is kept, never the audio.")
                    .settingsCaption()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            granted = AccessibilityAccess.isGranted
        }
    }

    /// A menu of the sounds for one cue; choosing one plays it.
    private func soundPicker(_ title: String, _ cue: DictationCue, _ selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            Text("None").tag(DictationCue.none)
            Divider()
            ForEach(DictationSound.all, id: \.name) { sound in
                Text(cue == .start && sound.isQuick ? "\(sound.name) (quick)" : sound.name).tag(sound.name)
            }
            // A name typed into config.yaml that is not in the list.
            if selection.wrappedValue != DictationCue.none, DictationSound.named(selection.wrappedValue)?.name != selection.wrappedValue {
                Text(selection.wrappedValue).tag(selection.wrappedValue)
            }
        }
        .onChange(of: selection.wrappedValue) { _, _ in model.dictation.preview(cue) }
    }
}

/// Observes UpdateManager directly: RecordingSettings only watches AppModel,
/// which does not republish when a nested object's phase changes.
private struct UpdateStatusView: View {
    @ObservedObject var updates: UpdateManager
    let install: () -> Void

    var body: some View {
        switch updates.phase {
        case .idle: EmptyView()
        case .checking: FigLoadingLabel(text: "Checking…")
        case .upToDate: Text("You're up to date.").foregroundStyle(.secondary)
        case let .available(release): Button("Update to v\(release.version)", action: install)
        case .downloading: FigLoadingLabel(text: "Downloading…", progress: updates.downloadProgress)
        case .installing: FigLoadingLabel(text: "Installing…")
        case let .failed(message): Text(message).foregroundStyle(.orange)
        }
    }
}

/// Shown under the key fields while the saved keys are locked, or when
/// saving one failed. Nothing otherwise.
private struct SecretsLockRow: View {
    @EnvironmentObject var settings: AppSettings
    @State private var confirmingRemoval = false

    var body: some View {
        if case .locked = settings.secretsState {
            HStack {
                Button("Unlock saved keys") { Task { await settings.unlockSecrets() } }
                Button("Remove saved keys…", role: .destructive) { confirmingRemoval = true }
            }
            .confirmationDialog("Remove all saved keys?", isPresented: $confirmingRemoval) {
                Button("Remove saved keys", role: .destructive) { settings.removeSecrets() }
            } message: {
                Text("figg forgets your Atlassian login and every API key, and you enter them again. Use this if they no longer unlock, for example after moving to a new Mac.")
            }
        }
        if let error = settings.secretsError {
            Text(error).settingsCaption()
        }
    }
}

struct SharingSettings: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            TextField("Atlassian site", text: $settings.config.sharing.atlassianSite, prompt: Text("https://your-site.atlassian.net"))
            // Disabled until the stored values are read, so typing cannot replace them unseen.
            TextField("Email", text: $settings.atlassianEmail)
                .disabled(!settings.secretsLoaded)
            SecureField("API token", text: $settings.atlassianToken)
                .disabled(!settings.secretsLoaded)
            SecretsLockRow()
            Link("Create an API token", destination: URL(string: "https://id.atlassian.com/manage-profile/security/api-tokens")!)
                .font(.caption)
            TextField("Confluence space key", text: $settings.config.sharing.confluenceSpace)
            TextField("Jira project key", text: $settings.config.sharing.jiraProject)
            Text("Email and API token are stored encrypted on this Mac and unlocked with Touch ID, not in config.yaml.").settingsCaption()
        }
    }
}

/// Which meeting apps figg may read, one checkbox each.
private struct MeetingAppsPicker: View {
    @Binding var apps: [String]
    static let choices: [(id: String, label: String)] = [
        ("zoom", "Zoom (desktop app)"),
        ("meet", "Google Meet (Chrome, Arc, Edge, Safari)"),
        ("teams", "Microsoft Teams (new Teams)"),
        ("slack", "Slack huddles"),
    ]

    var body: some View {
        LabeledContent("Meeting apps") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Self.choices, id: \.id) { choice in
                    Toggle(choice.label, isOn: Binding(
                        get: { apps.contains(choice.id) },
                        set: { on in
                            if on, !apps.contains(choice.id) { apps.append(choice.id) }
                            if !on { apps.removeAll { $0 == choice.id } }
                        }))
                    .toggleStyle(.checkbox)
                }
            }
        }
    }
}

/// Whether figg can read the meeting app's window, with a way to allow it.
private struct MeetingAppNamesStatus: View {
    let enabled: Bool
    /// "Tell different speakers apart" is on.
    var separating = true
    @State private var granted = AccessibilityAccess.isGranted

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("figg reads who is on the call and who the meeting app shows as talking, and uses their names instead of \"Them 1\", \"Them 2\". Zoom works best in Speaker view, Google Meet with captions on; Teams shows no talking cue, so its names are matched from who is unmuted. It needs Accessibility permission to read only the meeting's window (in a browser, only the Meet tab); only names are read, on this Mac.")
                .settingsCaption()
            if !separating {
                Text("With \"Tell different speakers apart\" off, the call is one voice to figg, so a name can only be put on a line when one person was shown talking.")
                    .settingsCaption()
            }
            if enabled {
                HStack {
                    Text(granted ? "Accessibility: allowed" : "Accessibility: not allowed yet")
                        .font(.caption)
                    if !granted {
                        Button("Fix in Permissions…") { PermissionCenter.open() }
                    }
                }
            }
        }
        // Pick up a grant made in System Settings while this window was open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            granted = AccessibilityAccess.isGranted
        }
    }
}

extension View {
    /// Small grey help text under a setting. A Form sizes its value column
    /// to the widest row, so an unwrapped caption sets the width of the whole
    /// pane and pushes the labels and buttons out of the window. Filling the
    /// column and growing downwards makes it wrap instead.
    func settingsCaption() -> some View {
        font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
