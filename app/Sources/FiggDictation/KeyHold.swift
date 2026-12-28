import CoreGraphics
import Foundation

/// Holds back the user's keys while a dictation is being transcribed and
/// typed, then presses them again (rules in `HeldKeys`).
///
/// An event tap is the only way to stop a key from reaching another app. It
/// has its own thread because figg types on the main thread: a tap served
/// there could not answer until the typing was over, and macOS would let
/// the keys through. It is switched on only while a dictation is on its
/// way, and needs the same Accessibility permission as typing; without it
/// keys simply pass.
public final class KeyHold: @unchecked Sendable {
    /// Marks the keys figg presses again, so figg does not take them for
    /// new ones.
    private static let mark: Int64 = 0x6669_6767
    private static let ownPID = Int64(ProcessInfo.processInfo.processIdentifier)

    private let lock = NSLock()
    /// Both guarded by `lock`.
    private var keys = HeldKeys<CGEvent>()
    private var tap: CFMachPort?

    public init() {}

    /// Whether this event is one figg made: typed text or a key passed on.
    public static func isOwn(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUnixProcessID) == ownPID
            || event.getIntegerValueField(.eventSourceUserData) == mark
    }

    /// Recording stopped: Return waits from now on.
    public func begin() -> Int { change { $0.begin() } }

    /// Set around typing, when every key waits.
    public func setTyping(_ typing: Bool) { change { $0.typing = typing } }

    /// Ends one dictation's hold and passes on what waited for it.
    public func finish(_ dictation: Int, textWentIn: Bool) {
        change { $0.finish(dictation, textWentIn: textWentIn) }
        passOn()
    }

    public func cancelAll() {
        change { $0.cancelAll() }
        passOn()
    }

    /// Presses the keys that are ready, in order.
    public func passOn() {
        while let event = change({ $0.next() }) {
            event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
            event.post(tap: .cghidEventTap)
        }
    }

    /// Changes the state, then turns the tap on or off to match.
    private func change<T>(_ body: (inout HeldKeys<CGEvent>) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        let result = body(&keys)
        if keys.isHolding, tap == nil { tap = makeTap() }
        if let tap, CGEvent.tapIsEnabled(tap: tap) != keys.isHolding {
            CGEvent.tapEnable(tap: tap, enable: keys.isHolding)
        }
        return result
    }

    private func makeTap() -> CFMachPort? {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        // Unretained: `DictationController` keeps this for as long as figg runs.
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let hold = Unmanaged<KeyHold>.fromOpaque(info).takeUnretainedValue()
                return hold.shouldPass(type, event) ? Unmanaged.passUnretained(event) : nil
            }, userInfo: me)
        else {
            NSLog("figg dictation: macOS refused the key hold; Return is not held back")
            return nil
        }
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
        }
        thread.name = "figg key hold"
        thread.qualityOfService = .userInteractive
        thread.start()
        return port
    }

    private func shouldPass(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout {
            lock.lock()
            defer { lock.unlock() }
            if let tap, keys.isHolding { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        guard type == .keyDown || type == .keyUp, !Self.isOwn(event), let copy = event.copy() else { return true }
        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        lock.lock()
        defer { lock.unlock() }
        if type == .keyUp { return keys.keyUp(code, event: copy) == .pass }
        return keys.keyDown(
            code, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            isShortcut: !event.flags.isDisjoint(with: [.maskCommand, .maskControl]), event: copy) == .pass
    }
}
