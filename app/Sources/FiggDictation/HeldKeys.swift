import Foundation

/// Which of the user's key presses wait while a dictation is on its way
/// into the app in front, and when they go on.
///
/// Typing a dictation takes a moment, and transcribing it takes longer.
/// Return pressed in that time used to reach the app at once, so a chat app
/// sent half the message, cut inside a word, and the rest landed in the
/// next one. Return now waits until the text is in.
///
/// Kept free of key events (`Event` is whatever the caller wants back) so
/// the rules can be tested; `KeyHold` is the part that talks to macOS.
///
/// - Return waits from the moment recording stops.
/// - Other keys wait only while figg types, or behind a Return already
///   waiting, so everything arrives in the order it was pressed.
/// - Esc never waits: it cancels. Command and Control shortcuts never wait
///   either, except with Return (Command+Return also sends).
public struct HeldKeys<Event> {
    public enum Verdict: Equatable, Sendable {
        /// Not figg's business: the app gets it now.
        case pass
        /// Kept, to be passed on later.
        case hold
        /// Swallowed: the auto-repeat of a key already waiting.
        case drop
    }

    private struct Entry {
        var event: Event
        var keyCode: UInt16
        /// The dictation this key was pressed after.
        var dictation: Int
    }

    /// Return and the keypad's Enter.
    public static var returnKeyCodes: Set<UInt16> { [36, 76] }

    private var waiting: [Entry] = []
    /// Dictations stopped but not yet in the app, oldest first.
    private var pending: [Int] = []
    private var lastDictation = 0
    /// Keys whose press is waiting, so their release waits too.
    private var down: Set<UInt16> = []
    /// figg is typing right now.
    public var typing = false

    public init() {}

    public var isHolding: Bool { typing || !pending.isEmpty || !waiting.isEmpty }

    /// A recording stopped. The number goes back to `finish`.
    public mutating func begin() -> Int {
        lastDictation += 1
        pending.append(lastDictation)
        return lastDictation
    }

    public mutating func keyDown(_ keyCode: UInt16, isRepeat: Bool = false, isShortcut: Bool = false, event: Event) -> Verdict {
        guard isHolding, keyCode != HoldToTalk.escapeKeyCode else { return .pass }
        if isRepeat, down.contains(keyCode) { return .drop }
        if !Self.returnKeyCodes.contains(keyCode) {
            guard !isShortcut, typing || !waiting.isEmpty else { return .pass }
        }
        down.insert(keyCode)
        add(event, keyCode)
        return .hold
    }

    public mutating func keyUp(_ keyCode: UInt16, event: Event) -> Verdict {
        // A key that went down before the hold, or whose press has already
        // been passed on, is released straight away.
        guard down.remove(keyCode) != nil, waiting.contains(where: { $0.keyCode == keyCode }) else { return .pass }
        add(event, keyCode)
        return .hold
    }

    private mutating func add(_ event: Event, _ keyCode: UInt16) {
        waiting.append(Entry(event: event, keyCode: keyCode, dictation: pending.last ?? lastDictation))
    }

    /// The dictation is in the app, or never will be. When it is not, the
    /// Return meant to send it is dropped: it would send whatever else was
    /// in the box. Finishing twice is harmless.
    public mutating func finish(_ dictation: Int, textWentIn: Bool) {
        guard let n = pending.firstIndex(of: dictation) else { return }
        pending.remove(at: n)
        if !textWentIn {
            waiting.removeAll { $0.dictation == dictation && Self.returnKeyCodes.contains($0.keyCode) }
        }
    }

    /// Esc: no dictation is coming any more.
    public mutating func cancelAll() {
        for dictation in pending { finish(dictation, textWentIn: false) }
    }

    /// The next key to pass on, or nil when none is ready. Taken one at a
    /// time, so a key pressed meanwhile still queues behind the others.
    public mutating func next() -> Event? {
        guard !typing, let first = waiting.first, !pending.contains(where: { $0 <= first.dictation }) else { return nil }
        return waiting.removeFirst().event
    }
}
