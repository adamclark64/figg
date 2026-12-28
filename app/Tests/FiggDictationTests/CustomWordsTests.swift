import FiggDictation
import Testing

@Suite struct CustomWordsTests {
    private let words = CustomWords([
        WordFix(heard: "Vercell", write: "vercel"), WordFix(heard: "ver sell", write: "vercel"),
        WordFix(heard: "fig", write: "figg"), WordFix(heard: "github", write: "GitHub"),
        WordFix(heard: "C++", write: "Cpp"),
    ])

    private func say(_ text: String, punctuation: Bool = false) -> String {
        DictationText.prepare([text], spokenPunctuation: punctuation, words: words)
    }

    @Test func replacesWholeWordsInAnyCase() {
        #expect(say("Deploy it on Vercell, please.") == "Deploy it on vercel, please.")
        #expect(say("on VERCELL") == "on vercel")
        #expect(say("push to github now") == "push to GitHub now")
        #expect(say("figs and configs") == "figs and configs")
    }

    @Test func keepsTheCapitalAtTheStartOfASentence() {
        #expect(say("Vercell is up. Fig is too.") == "Vercel is up. Figg is too.")
        #expect(say("Github is up.") == "GitHub is up.")
    }

    @Test func worksInsidePossessivesAndAddresses() {
        #expect(say("open Vercell.com and Vercell's docs") == "open vercel.com and vercel's docs")
        #expect(say("Vercell.com is up") == "vercel.com is up")
    }

    @Test func matchesSeveralWords() {
        #expect(say("use ver sell.") == "use vercel.")
        #expect(say("use ver sell's docs") == "use vercel's docs")
        #expect(say("use ver. Sell it") == "use ver. Sell it")
        #expect(say("use ver") == "use ver")
    }

    @Test func symbolsArePartOfTheWord() {
        #expect(say("vitamin C and C++.") == "vitamin C and Cpp.")
    }

    @Test func runsWithSpokenPunctuation() {
        #expect(say("try fig comma then Vercell period", punctuation: true) == "try figg, then vercel.")
    }

    @Test func emptyEntriesDoNothing() {
        let empty = CustomWords([WordFix(heard: " ", write: "x"), WordFix(heard: "x", write: "")])
        #expect(DictationText.prepare(["x y"], words: empty) == "x y")
    }
}

@Suite struct CorrectionWatchTests {
    private let fix = WordFix(heard: "Vercell", write: "vercel")

    /// Feeds one reading every half second and returns all that was reported.
    private func watch(_ typed: String, _ readings: [String?]) -> [WordFix] {
        var watch = CorrectionWatch(typed: typed)
        return readings.enumerated().flatMap { n, text in watch.read(text, at: Double(n) / 2) }
    }

    private func hold(_ text: String) -> [String?] { Array(repeating: text, count: 7) }

    @Test func seesACorrectedWord() {
        #expect(watch("Put it on Vercell today.", ["Hi. Put it on Vercell today."] + hold("Hi. Put it on vercel today.")) == [fix])
    }

    @Test func seesTheLastWordWhileTypingGoesOn() {
        let on = hold("on vercel") + hold("on vercel and then some more")
        #expect(watch("on Vercell", ["on Vercell"] + on) == [fix])
    }

    @Test func waitsForTheWordToBeFinished() {
        #expect(watch("on Vercell now", ["on Vercell now", "on verc now", "on verce now"] + hold("on vercel now")) == [fix])
        #expect(watch("on Vercell now", ["on Vercell now", "on verce now", "on vercel now"]).isEmpty)
    }

    @Test func countsAFixSentStraightAway() {
        #expect(watch("on Vercell now", ["on Vercell now", "on vercel now", "on vercel now", ""]) == [fix])
        #expect(watch("on Vercell now", ["on Vercell now", "on vercel now", "on vercel now", nil]) == [fix])
        #expect(watch("on Vercell now", ["on Vercell now", "on verce now", ""]).isEmpty)
    }

    @Test func sharedEndingsAreLeftOut() {
        #expect(watch("see Vercell.com now", ["see Vercell.com now"] + hold("see vercel.com now")) == [fix])
    }

    @Test func seesSplitWordsAndSeveralFixes() {
        #expect(watch("use ver sell now", ["use ver sell now"] + hold("use vercel now")) == [WordFix(heard: "ver sell", write: "vercel")])
        #expect(watch("use ver sell", ["use ver sell"] + hold("use vercel")) == [WordFix(heard: "ver sell", write: "vercel")])
        let two = watch("put Vercell and then Netlifi up", ["put Vercell and then Netlifi up"] + hold("put vercel and then Netlify up"))
        #expect(two == [WordFix(heard: "Netlifi", write: "Netlify"), fix])
    }

    @Test func addedAndRemovedWordsAreNotCorrections() {
        #expect(watch("put it on the site", ["put it on the site"] + hold("please put it on the site")).isEmpty)
        #expect(watch("put it on the site", ["put it on the site"] + hold("put it on the new site")).isEmpty)
        #expect(watch("put it on the site", ["put it on the site"] + hold("put on the site")).isEmpty)
        #expect(watch("put it on the site", ["put it on the site"] + hold("put it on the site and go")).isEmpty)
        #expect(watch("put it on the site", ["put it on the site"] + hold("something else entirely was written")).isEmpty)
    }

    @Test func textNeverFoundReportsNothing() {
        #expect(watch("on Vercell", [nil, "", "other text"] + hold("on vercel")).isEmpty)
    }
}

@Suite struct WordLearningTests {
    private let dictionary: Set<String> = ["there", "fig", "deploy", "super", "base", "it"]

    private func learns(_ heard: String, _ write: String, known: [WordFix] = []) -> Bool {
        WordLearning.isWorthLearning(WordFix(heard: heard, write: write), known: known) { dictionary.contains($0.lowercased()) }
    }

    @Test func learnsMisheardNames() {
        #expect(learns("Vercell", "vercel"))
        #expect(learns("Versal", "Vercel"))
        #expect(learns("ver sell", "vercel"))
        #expect(learns("Cooper Netties", "Kubernetes"))
        #expect(learns("github", "GitHub"))
    }

    @Test func neverLearnsARealWord() {
        #expect(!learns("there", "their"))
        #expect(!learns("fig", "figg"))
        #expect(!learns("super base", "Supabase"))
    }

    @Test func ignoresOrdinaryEdits() {
        #expect(!learns("Vercell", "Netlify"))
        #expect(!learns("vercel", "vercels"))
        #expect(!learns("vercel's", "vercel"))
        #expect(!learns("vercel", "Vercel"))
        #expect(!learns("js", "ts"))
        #expect(!learns("2025", "2026"))
    }

    @Test func undoingAnEntryDoesNotAddItsOpposite() {
        #expect(!learns("figg", "figs", known: [WordFix(heard: "fig", write: "figg")]))
    }
}

@Suite struct CorrectionAppTests {
    @Test func whereCorrectionsAreRead() {
        #expect(InsertionRouter.canWatchCorrections(bundleID: "com.apple.Notes"))
        #expect(!InsertionRouter.canWatchCorrections(bundleID: "com.apple.Terminal"))
        #expect(!InsertionRouter.canWatchCorrections(bundleID: nil))
        #expect(InsertionRouter.needsAccessibilitySwitch(bundleID: "com.tinyspeck.slackmacgap"))
        #expect(!InsertionRouter.needsAccessibilitySwitch(bundleID: "com.google.Chrome"))
        #expect(!InsertionRouter.needsAccessibilitySwitch(bundleID: "com.apple.Notes"))
    }
}
