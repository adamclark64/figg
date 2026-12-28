import Foundation

/// Spots the words a user retypes in a dictation figg has just typed, from
/// repeated readings of the text field. Pure logic, so it is testable
/// without another app; `CorrectionWatcher` does the reading.
public struct CorrectionWatch: Sendable {
    /// A correction has to stay unchanged this long: a word half way
    /// through being retyped ("verc") is not the correction.
    public static let settleSeconds = 2.5

    private let typed: [Substring]
    /// The words in front of the dictation, once it has been found.
    private var before: [Substring]?
    private var seen: [WordFix: (since: TimeInterval, readings: Int)] = [:]
    private var reported: Set<WordFix> = []

    /// The dictation was found in the field.
    public var isFound: Bool { before != nil }
    /// The text is gone (sent, cleared, field closed): nothing more to see.
    public private(set) var isOver = false

    public init(typed: String) {
        self.typed = typed.split(whereSeparator: \.isWhitespace)
    }

    /// Takes one reading of the field (nil when it could not be read) and
    /// returns the corrections that are now settled. Each is returned once.
    public mutating func read(_ value: String?, at now: TimeInterval) -> [WordFix] {
        guard !isOver, !typed.isEmpty else { return [] }
        let words = (value ?? "").split(whereSeparator: \.isWhitespace)
        guard let before else {
            before = Self.lastIndex(of: typed, in: words).map { Array(words[..<$0]) }
            return []
        }
        guard words.count > before.count, words.starts(with: before) else {
            // The message was sent, often straight after the fix. Take what
            // held still for two readings; anything newer may be half typed.
            isOver = true
            return report(seen.filter { $0.value.readings >= 2 }.map(\.key))
        }
        let current = Set(Self.changes(from: typed, to: Array(words[before.count...])))
        seen = seen.filter { current.contains($0.key) }
        for fix in current {
            let old = seen[fix] ?? (since: now, readings: 0)
            seen[fix] = (old.since, old.readings + 1)
        }
        return report(seen.filter { now - $0.value.since >= Self.settleSeconds }.map(\.key))
    }

    private mutating func report(_ fixes: [WordFix]) -> [WordFix] {
        let new = fixes.filter { !reported.contains($0) }.sorted { $0.heard < $1.heard }
        reported.formUnion(new)
        return new
    }

    static func lastIndex(of needle: [Substring], in words: [Substring]) -> Int? {
        guard !needle.isEmpty, words.count >= needle.count else { return nil }
        return stride(from: words.count - needle.count, through: 0, by: -1).first {
            words[$0..<($0 + needle.count)].elementsEqual(needle)
        }
    }

    /// Edits tried where the texts part, as (dictated words, words now).
    /// Added words come first: only then does "the new site" not read as
    /// "site" swapped for "new".
    private static let steps = [(0, 1), (0, 2), (1, 1), (1, 0), (2, 1), (1, 2), (3, 1), (1, 3), (2, 0)]

    /// The words that were swapped for others. `new` may run on past the
    /// dictation. Walks both texts together; where they differ it takes the
    /// smallest edit after which the next words agree again, and stops at
    /// the first place it cannot (a rewrite, not a correction).
    static func changes(from old: [Substring], to new: [Substring]) -> [WordFix] {
        let a = old.map { WordParts($0).body }, b = new.map { WordParts($0).body }
        let lowerA = a.map { $0.lowercased() }, lowerB = b.map { $0.lowercased() }
        var out: [WordFix] = []
        var i = 0, j = 0
        while i < a.count {
            if j < b.count, a[i] == b[j] {
                i += 1
                j += 1
                continue
            }
            let step = steps.first { x, y in
                guard i + x <= a.count, j + y <= b.count else { return false }
                let check = min(2, a.count - i - x)
                // At the end of the dictation nothing after it can confirm
                // the edit, so only a plain swap for one word counts.
                guard check > 0 else { return x > 0 && y == 1 }
                return (0..<check).allSatisfy { j + y + $0 < b.count && lowerA[i + x + $0] == lowerB[j + y + $0] }
            }
            guard let (x, y) = step else { break }
            if x > 0, y > 0 { out.append(fix(Array(a[i..<(i + x)]), Array(b[j..<(j + y)]))) }
            i += x
            j += y
        }
        return out
    }

    /// The change as a word-list entry, without an ending both sides share:
    /// "Vercell.com" to "vercel.com" is about "Vercell".
    private static func fix(_ heard: [String], _ write: [String]) -> WordFix {
        var heard = heard, write = write
        let h = WordParts(heard[heard.count - 1][...]).stems.last, w = WordParts(write[write.count - 1][...]).stems.last
        if let h, let w, !h.suffix.isEmpty, h.suffix == w.suffix {
            heard[heard.count - 1] = String(h.word)
            write[write.count - 1] = String(w.word)
        }
        return WordFix(heard: heard.joined(separator: " "), write: write.joined(separator: " "))
    }
}

/// Decides whether a retyped word says how a name is spelled, or is just an
/// edit. An entry changes every later dictation, so in doubt the answer is
/// no: the user can still add the word by hand.
public enum WordLearning {
    /// `isWord` says whether a word is in the dictionary. A real word is
    /// never learned ("their" for "there", "fig" for "figg"), because the
    /// entry would then spoil the times it was meant.
    public static func isWorthLearning(_ fix: WordFix, known: [WordFix], isWord: (String) -> Bool) -> Bool {
        let heard = fix.heard.lowercased(), write = fix.write.lowercased()
        let a = letters(heard), b = letters(write)
        guard a.count >= 3, b.count >= 3, a.count <= 40, b.count <= 40,
              a.contains(where: \.isLetter), b.contains(where: \.isLetter) else { return false }
        if heard == write {
            // Only capitals changed. A first capital may just be where the
            // word sits in the sentence; "GitHub" can only be its spelling.
            guard fix.heard != fix.write, fix.write.dropFirst().contains(where: \.isUppercase) else { return false }
        }
        // Undoing what the list itself wrote must not add its opposite.
        guard !known.contains(where: { $0.write.lowercased() == heard }) else { return false }
        guard !isInflection(heard, write), !isInflection(write, heard) else { return false }
        // Sounds alike means spelled alike. "Vercell" to "Netlify" is a
        // change of mind.
        guard distance(a, b) * 2 <= max(a.count, b.count) else { return false }
        return fix.heard.split(separator: " ").contains { !isWord(String($0)) }
    }

    private static func letters(_ s: String) -> [Character] { s.filter { $0.isLetter || $0.isNumber } }

    /// The same word in another form ("deploy", "deploys").
    private static func isInflection(_ base: String, _ other: String) -> Bool {
        ["s", "es", "d", "ed", "ing", "'s", "’s"].contains { base + $0 == other }
    }

    /// Letters to add, drop or change to turn one into the other.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (x == y ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = next
            }
        }
        return row[b.count]
    }
}
