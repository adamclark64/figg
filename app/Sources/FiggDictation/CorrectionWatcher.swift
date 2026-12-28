import ApplicationServices
import Foundation

/// Reads the text field figg has just typed into, twice a second for up to
/// a minute, and reports the words the user corrects there. The text is
/// compared in memory and dropped: never saved, logged or sent.
@MainActor
public final class CorrectionWatcher {
    /// How long after typing a correction still counts.
    nonisolated static let watchSeconds = 60.0
    /// How long to look for the typed text. An Electron app needs a couple
    /// of seconds to start describing its page.
    nonisolated static let findSeconds = 8.0
    /// Longer fields are documents: reading them twice a second would slow
    /// the app down.
    nonisolated static let longestField = 20_000

    private var task: Task<Void, Never>?

    public init() {}

    public func stop() {
        task?.cancel()
        task = nil
    }

    /// Watches the field in focus in app `pid` for changes to `typed`.
    public func start(typed: String, bundleID: String?, pid: pid_t, onCorrection: @escaping @MainActor ([WordFix]) -> Void) {
        stop()
        guard InsertionRouter.canWatchCorrections(bundleID: bundleID), AXIsProcessTrusted() else { return }
        let needsSwitch = InsertionRouter.needsAccessibilitySwitch(bundleID: bundleID)
        // Off the main thread: each call can wait on the other app.
        task = Task.detached(priority: .utility) {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.25)
            if needsSwitch {
                AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            }
            var watch = CorrectionWatch(typed: typed)
            var field: AXUIElement?
            let start = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled, !watch.isOver {
                try? await Task.sleep(for: .milliseconds(500))
                let now = ProcessInfo.processInfo.systemUptime
                guard !Task.isCancelled, now - start < (watch.isFound ? Self.watchSeconds : Self.findSeconds) else { return }
                // Once found, the same field is read even if focus moves on.
                if !watch.isFound { field = Self.focusedField(app) }
                let fixes = watch.read(field.flatMap(Self.text), at: now)
                guard !fixes.isEmpty, !Task.isCancelled else { continue }
                await onCorrection(fixes)
            }
        }
    }

    private nonisolated static func focusedField(_ app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.25)
        let field = FocusedField(
            bundleID: nil, role: TextInserter.string(element, kAXRoleAttribute),
            subrole: TextInserter.string(element, kAXSubroleAttribute))
        return field.isPasswordField ? nil : element
    }

    private nonisolated static func text(_ element: AXUIElement) -> String? {
        var count: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXNumberOfCharactersAttribute as CFString, &count) == .success,
           let count = count as? Int, count > longestField { return nil }
        guard let text = TextInserter.string(element, kAXValueAttribute), text.utf16.count <= longestField else { return nil }
        return text
    }
}
