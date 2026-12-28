import Foundation

/// One entry in the user's word list: what the transcriber writes, and what
/// should be typed in its place ("Vercell" becomes "vercel").
public struct WordFix: Hashable, Sendable {
    public var heard: String
    public var write: String

    public init(heard: String, write: String) {
        self.heard = heard
        self.write = write
    }
}

/// The user's word list, applied to a dictation before it is typed. Whole
/// words only, ignoring case, one dictionary lookup per word: it runs on
/// every live preview and again on the way to the cursor.
public struct CustomWords: Sendable {
    public static let none = CustomWords([])

    private struct Entry: Sendable {
        var words: [String]
        var write: String
    }

    /// Entries by their first word, longest first, so "ver sell" is tried
    /// before "ver".
    private let byFirstWord: [String: [Entry]]

    public init(_ fixes: [WordFix]) {
        var table: [String: [Entry]] = [:]
        for fix in fixes {
            let words = fix.heard.split(whereSeparator: \.isWhitespace).map { WordParts($0).body.lowercased() }
            let write = fix.write.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = words.first, !write.isEmpty else { continue }
            table[first, default: []].append(Entry(words: words, write: write))
        }
        byFirstWord = table.mapValues { $0.sorted { $0.words.count > $1.words.count } }
    }

    public func apply(_ tokens: [Substring]) -> [Substring] {
        guard !byFirstWord.isEmpty else { return tokens }
        var out: [Substring] = []
        out.reserveCapacity(tokens.count)
        var i = 0
        while i < tokens.count {
            guard let (count, text) = match(tokens, at: i, startsSentence: FillerWords.startsSentence(at: out)) else {
                out.append(tokens[i])
                i += 1
                continue
            }
            out.append(Substring(text))
            i += count
        }
        return out
    }

    private func match(_ tokens: [Substring], at i: Int, startsSentence: Bool) -> (Int, String)? {
        let first = WordParts(tokens[i])
        // The whole word, then the word inside "Vercell's" or "vercell.com".
        for stem in first.stems {
            guard let entries = byFirstWord[stem.word.lowercased()] else { continue }
            for entry in entries {
                let n = entry.words.count
                guard let last = n == 1 ? (parts: first, suffix: stem.suffix) : rest(of: entry, tokens, at: i, first: first)
                else { continue }
                var write = entry.write
                // "Vercell is down." still starts with a capital. A word
                // written with its own capitals ("iPhone") is left as it is,
                // and so is an address ("vercel.com").
                if startsSentence, first.body.first?.isUppercase == true, write == write.lowercased(),
                   !last.suffix.hasPrefix(".") {
                    write = FillerWords.capitalized(Substring(write))
                }
                return (n, first.lead + write + last.suffix + last.parts.trail)
            }
        }
        return nil
    }

    /// The last word of a several-word entry when all of it is there with
    /// no punctuation between ("ver. Sell" is two sentences).
    private func rest(of entry: Entry, _ tokens: [Substring], at i: Int, first: WordParts) -> (parts: WordParts, suffix: String)? {
        let n = entry.words.count
        guard i + n <= tokens.count, first.trail.isEmpty, first.body.lowercased() == entry.words[0] else { return nil }
        for k in 1..<n {
            let parts = WordParts(tokens[i + k])
            guard parts.lead.isEmpty else { return nil }
            if k == n - 1 {
                return parts.stems.first { $0.word.lowercased() == entry.words[k] }.map { (parts, $0.suffix) }
            }
            guard parts.trail.isEmpty, parts.body.lowercased() == entry.words[k] else { return nil }
        }
        return nil
    }
}

/// A word split from the punctuation around it: `("Vercell,` is `("`,
/// `Vercell` and `,`. Only sentence punctuation counts, so "C++" is whole.
struct WordParts {
    var lead: String
    var body: String
    var trail: String

    private static let marks: Set<Character> = [
        ".", ",", "!", "?", ";", ":", "…", "\"", "'", "“", "”", "‘", "’", "(", ")", "[", "]", "{", "}",
    ]

    init(_ token: Substring) {
        guard let start = token.firstIndex(where: { !Self.marks.contains($0) }),
              let end = token.lastIndex(where: { !Self.marks.contains($0) }) else {
            (lead, body, trail) = ("", String(token), "")
            return
        }
        lead = String(token[..<start])
        body = String(token[start...end])
        trail = String(token[token.index(after: end)...])
    }

    /// The body, then the word inside it when it ends in 's or is the start
    /// of an address.
    var stems: [(word: Substring, suffix: String)] {
        var out: [(word: Substring, suffix: String)] = [(body[...], "")]
        for ending in ["'s", "’s"] where body.hasSuffix(ending) && body.count > ending.count {
            out.append((body.dropLast(ending.count), ending))
        }
        if let dot = body.firstIndex(of: "."), dot > body.startIndex, body[body.index(after: dot)...].first?.isLetter == true {
            out.append((body[..<dot], String(body[dot...])))
        }
        return out
    }
}
