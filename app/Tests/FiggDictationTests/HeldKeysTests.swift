import FiggDictation
import Testing

@Suite struct HeldKeysTests {
    let enter: UInt16 = 36
    let a: UInt16 = 0

    private func drain(_ keys: inout HeldKeys<String>) -> [String] {
        var out: [String] = []
        while let e = keys.next() { out.append(e) }
        return out
    }

    @Test func nothingWaitsWithoutADictation() {
        var k = HeldKeys<String>()
        #expect(k.keyDown(enter, event: "enter") == .pass)
        #expect(k.keyUp(enter, event: "enter up") == .pass)
        #expect(!k.isHolding)
    }

    @Test func returnWaitsForTheTextAndGoesOnOnce() {
        var k = HeldKeys<String>()
        let d = k.begin()
        #expect(k.keyDown(enter, event: "enter") == .hold)
        #expect(k.keyDown(enter, isRepeat: true, event: "again") == .drop)
        #expect(k.keyUp(enter, event: "enter up") == .hold)
        k.typing = true
        #expect(k.next() == nil)
        k.typing = false
        #expect(k.next() == nil)
        k.finish(d, textWentIn: true)
        #expect(drain(&k) == ["enter", "enter up"])
        #expect(!k.isHolding)
    }

    @Test func otherKeysWaitOnlyWhileTypingOrBehindReturn() {
        var k = HeldKeys<String>()
        let d = k.begin()
        #expect(k.keyDown(a, event: "a1") == .pass)
        #expect(k.keyUp(a, event: "a1 up") == .pass)
        #expect(k.keyDown(enter, event: "enter") == .hold)
        #expect(k.keyDown(a, event: "a2") == .hold)
        k.finish(d, textWentIn: true)
        #expect(drain(&k) == ["enter", "a2"])
        k.typing = true
        #expect(k.keyDown(a, event: "a3") == .hold)
    }

    @Test func escapeAndShortcutsPassButCommandReturnWaits() {
        var k = HeldKeys<String>()
        _ = k.begin()
        k.typing = true
        #expect(k.keyDown(HoldToTalk.escapeKeyCode, event: "esc") == .pass)
        #expect(k.keyDown(48, isShortcut: true, event: "cmd tab") == .pass)
        #expect(k.keyDown(enter, isShortcut: true, event: "cmd enter") == .hold)
    }

    @Test func returnIsDroppedWhenTheTextNeverArrives() {
        var k = HeldKeys<String>()
        let d = k.begin()
        _ = k.keyDown(enter, event: "enter")
        _ = k.keyUp(enter, event: "enter up")
        _ = k.keyDown(a, event: "a")
        k.finish(d, textWentIn: false)
        #expect(drain(&k) == ["a"])
        #expect(!k.isHolding)
    }

    @Test func escapeEndsEveryHold() {
        var k = HeldKeys<String>()
        let first = k.begin()
        _ = k.begin()
        _ = k.keyDown(enter, event: "enter")
        k.cancelAll()
        #expect(drain(&k).isEmpty)
        #expect(!k.isHolding)
        // The cancelled transcription reports in later.
        k.finish(first, textWentIn: false)
        #expect(k.keyDown(enter, event: "enter") == .pass)
    }

    /// Return after a second dictation must not be let go by the first.
    @Test func eachReturnWaitsForItsOwnDictation() {
        var k = HeldKeys<String>()
        let first = k.begin()
        _ = k.keyDown(enter, event: "send first")
        _ = k.keyUp(enter, event: "up")
        let second = k.begin()
        _ = k.keyDown(enter, event: "send second")
        k.finish(first, textWentIn: true)
        #expect(drain(&k) == ["send first", "up"])
        k.finish(second, textWentIn: true)
        #expect(drain(&k) == ["send second"])
    }

    @Test func aKeyPressedWhilePassingOnStaysInOrder() {
        var k = HeldKeys<String>()
        let d = k.begin()
        _ = k.keyDown(enter, event: "enter")
        _ = k.keyDown(a, event: "a")
        k.finish(d, textWentIn: true)
        #expect(k.next() == "enter")
        #expect(k.keyDown(1, event: "s") == .hold)
        #expect(drain(&k) == ["a", "s"])
        // Its press has gone on, so its release does not wait.
        #expect(k.keyUp(enter, event: "enter up") == .pass)
    }
}
