import Foundation

/// How the dictated text goes into the app in front. None of them use the
/// clipboard: the user's clipboard is left exactly as it was.
public enum InsertionMethod: Equatable, Sendable {
    /// Replace the focused field's selection through Accessibility. Exact and
    /// instant in native Cocoa apps.
    case accessibility
    /// Type the text as keystrokes. Works in browsers, Electron apps and
    /// terminals, whose fields ignore (or pretend to accept) the AX write.
    case keystrokes
    /// Do not put it anywhere; it stays in figg's history.
    case none(NotInsertedReason)
}

public enum NotInsertedReason: String, Equatable, Sendable {
    case passwordField
    case noPermission
    case noFocusedApp
}

/// What figg knows about the focused element when it is time to insert.
public struct FocusedField: Equatable, Sendable {
    public var bundleID: String?
    /// AXRole and AXSubrole of the focused element, when Accessibility can see one.
    public var role: String?
    public var subrole: String?

    public init(bundleID: String?, role: String? = nil, subrole: String? = nil) {
        self.bundleID = bundleID
        self.role = role
        self.subrole = subrole
    }

    public var isPasswordField: Bool {
        subrole == "AXSecureTextField" || role == "AXSecureTextField"
    }
}

/// What figg types for a line break in dictated text.
public enum TypedLineBreak: Equatable, Sendable {
    /// Shift+Return: a new line in chat apps, browsers and editors alike.
    case shiftReturn
    /// A space: the field holds one line, or it is a terminal.
    case space
}

/// Picks an insertion method. The AX write is tried first only in apps
/// where it is known to work; elsewhere figg types. A failed AX write falls
/// back to typing (see `TextInserter`).
public enum InsertionRouter {
    /// Apps whose text fields need typed keystrokes: browsers, Electron and
    /// other web-view apps, terminals. Matched as a bundle ID prefix.
    public static let keystrokeApps: [String] = [
        "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser",
        "org.mozilla.firefox", "com.operasoftware", "com.vivaldi", "com.apple.Safari",
        "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.VSCode", "com.todesktop",
        "com.anthropic.claudefordesktop", "com.openai.chat", "md.obsidian", "notion.id",
        "com.figma.Desktop", "com.linear", "com.spotify.client", "us.zoom.xos", "com.microsoft.teams",
        "com.electron", "com.github.GitHubClient",
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "io.alacritty",
    ]

    public static func method(for field: FocusedField, trusted: Bool) -> InsertionMethod {
        guard trusted else { return .none(.noPermission) }
        guard let bundleID = field.bundleID else { return .none(.noFocusedApp) }
        if field.isPasswordField { return .none(.passwordField) }
        if keystrokeApps.contains(where: { bundleID.hasPrefix($0) }) { return .keystrokes }
        // No text element visible to AX: typing still reaches whatever has focus.
        guard field.role != nil else { return .keystrokes }
        return .accessibility
    }

    /// Terminals, where a line break would run what has been typed so far.
    public static let terminalApps: [String] = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "io.alacritty",
    ]

    /// Browsers. Their pages are only readable once a switch is set that can
    /// slow the whole browser down, so figg does not set it for this.
    static let browserApps: [String] = [
        "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser",
        "org.mozilla.firefox", "com.operasoftware", "com.vivaldi", "com.apple.Safari",
    ]

    /// Whether figg may look for corrections in this app. Not in a terminal:
    /// its "field" is the whole screen, output included.
    public static func canWatchCorrections(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return !terminalApps.contains { bundleID.hasPrefix($0) }
    }

    /// Apps built on a web view that need asking before they describe their
    /// text fields to Accessibility (Slack, the Claude app).
    public static func needsAccessibilitySwitch(bundleID: String?) -> Bool {
        guard let bundleID, canWatchCorrections(bundleID: bundleID) else { return false }
        return keystrokeApps.contains { bundleID.hasPrefix($0) } && !browserApps.contains { bundleID.hasPrefix($0) }
    }

    /// Fields that hold one line: a line break has nowhere to go, and Return
    /// in them does something else (search, open the address).
    static let singleLineRoles: Set<String> = ["AXTextField", "AXComboBox", "AXSearchField"]

    public static func isSingleLine(_ field: FocusedField) -> Bool {
        field.role.map(singleLineRoles.contains) ?? false
    }

    /// How a line break is typed as keystrokes. Never a bare Return: in chat
    /// apps that sends the message half way through a dictation.
    public static func typedLineBreak(for field: FocusedField) -> TypedLineBreak {
        if isSingleLine(field) { return .space }
        if let bundleID = field.bundleID, terminalApps.contains(where: { bundleID.hasPrefix($0) }) { return .space }
        return .shiftReturn
    }

    /// Whether a field's value after the AX write shows the text went in.
    /// Some fields report success and change nothing.
    public static func axWriteTookEffect(before: String?, after: String?, inserted: String) -> Bool {
        guard let after else { return false }
        if let before, before == after { return false }
        return after.contains(inserted)
    }
}

/// Splits text into pieces small enough for one synthetic key event.
/// CGEvent carries at most 20 UTF-16 units per event; pieces never split a
/// character (emoji, accented letters).
public enum KeystrokeChunks {
    /// How much text one typed key event carries: one character, as a real
    /// key press does. A browser or Electron app takes an event holding
    /// several characters down its input-method path, not its typing path,
    /// and web editors fed a burst of those have shown a stray letter glued
    /// to the front of the text. One character an event is slower (about a
    /// millisecond each) but is what every app is built to receive.
    public static let unitsPerTypedEvent = 1

    /// The pieces to type, one key event each: one character per event,
    /// except that a space rides in the same event as the character before
    /// it ("y ").
    ///
    /// A space typed on its own can become ". " in apps that update their
    /// text asynchronously (Slack and other Electron apps). Typed a
    /// millisecond apart, macOS still sees the text as it was at the last
    /// space, takes the new space for a second one, and with "Add period
    /// with double-space" on replaces the earlier space with ". " and drops
    /// the new one: "Engineering. absolutelyslayed." for "Engineering
    /// absolutely slayed." No lone space, no double space to see.
    /// A space with nothing before it in the text (the gap figg adds before
    /// a second dictation) is still typed alone: nothing has been typed yet,
    /// so the app is not behind.
    public static func typedEvents(_ text: String) -> [String] {
        var out: [String] = []
        out.reserveCapacity(text.count)
        for ch in text {
            if ch == " ", let last = out.last, last.last != " ", last.utf16.count + 1 <= 20 {
                out[out.count - 1].append(ch)
            } else {
                out.append(String(ch))
            }
        }
        return out
    }

    public static func split(_ text: String, maxUTF16: Int = 20) -> [String] {
        var out: [String] = []
        var current = ""
        var units = 0
        for ch in text {
            let n = ch.utf16.count
            if units + n > maxUTF16, !current.isEmpty {
                out.append(current)
                current = ""
                units = 0
            }
            current.append(ch)
            units += n
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}

/// Final touches on transcribed text before it is inserted.
public enum DictationText {
    /// Joins segments, squeezes whitespace and adds a leading space when the
    /// text before the cursor ends in a letter or punctuation, so a second
    /// dictation does not run into the first. With `spokenPunctuation`,
    /// spoken marks and breaks ("comma", "new paragraph") become the marks
    /// themselves; the result can then hold line breaks. With
    /// `removeFillers`, "um", "uh" and words said twice by accident go first
    /// (`FillerWords`). `words` is the user's own list of spellings, applied
    /// before the spoken marks.
    public static func prepare(
        _ segments: [String], precedingCharacter: Character? = nil, spokenPunctuation: Bool = false,
        removeFillers: Bool = false, words custom: CustomWords = .none
    ) -> String {
        let heard = segments.flatMap { $0.split(whereSeparator: \.isWhitespace) }
        let words = custom.apply(removeFillers ? FillerWords.remove(heard) : heard)
        guard !words.isEmpty else { return "" }
        let joined = spokenPunctuation ? SpokenPunctuation.english.apply(words) : words.joined(separator: " ")
        guard let first = joined.first else { return "" }
        // A mark or a break said first belongs to the text already there.
        let hugsLeft = spokenPunctuation && (first.isNewline || ".,?!:;)]".contains(first))
        if !hugsLeft, let prev = precedingCharacter, !prev.isWhitespace, !"([{\"'".contains(prev) {
            return " " + joined
        }
        return joined
    }

    /// The text with each line break turned into a space, for places that
    /// hold one line: a search field, a terminal prompt, the dictation panel.
    public static func singleLine(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
