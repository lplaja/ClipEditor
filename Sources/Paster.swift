import AppKit
import ApplicationServices

/// Pastes into the app that was active before the panel opened (simulated Cmd+V).
/// Needs the Accessibility permission in System Settings > Privacy & Security.
enum Paster {
    nonisolated(unsafe) private static var lastApp: NSRunningApplication?
    nonisolated(unsafe) private static var observer: NSObjectProtocol?

    /// Remembers the last app (other than this one) that was in the foreground.
    static func startTracking() {
        guard observer == nil else { return }
        let me = Bundle.main.bundleIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != me {
            lastApp = front
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != me else { return }
            lastApp = app
        }
    }

    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    static func pasteIntoPreviousApp() {
        lastApp?.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { sendCommandV() }
    }

    private static func sendCommandV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9   // V key
        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
