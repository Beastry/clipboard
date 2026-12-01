import AppKit
import ApplicationServices
import Carbon

/// Puts plain text on the general pasteboard and asks the previously frontmost app to accept Command-V.
/// Synthetic keystrokes require Accessibility permission. This type never logs the text it writes.
enum PasteService {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that adds this app to the Accessibility list. The prompt is asynchronous.
    @discardableResult
    static func requestAccessibilityPrompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    static func openAccessibilitySettings() -> Bool {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        ]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) {
                return true
            }
        }
        return false
    }

    /// Writes `text` and returns the pasteboard change count after the write.
    /// Returns nil when AppKit rejects the write. The text is not logged.
    static func placeOnPasteboard(_ text: String) -> Int? {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { return nil }
        return pasteboard.changeCount
    }

    /// Cooperative handoff for macOS 14+. `activate(options: .activateIgnoringOtherApps)` is not used;
    /// that option is ignored by the system. Returns whether the activation request was allowed.
    @discardableResult
    static func handOff(to app: NSRunningApplication?) -> Bool {
        guard let app, !app.isTerminated else { return false }
        NSApp.yieldActivation(to: app)
        return app.activate(from: NSRunningApplication.current)
    }

    /// Posts Command-V. Returns false when the events cannot be created. Delivery still depends on Accessibility.
    static func postCommandV() -> Bool {
        let key = CGKeyCode(kVK_ANSI_V)
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
