import AppKit
import ApplicationServices

/// Pega en la app que tenías abierta antes de abrir el panel (Cmd+V simulado).
/// Necesita el permiso de Accesibilidad en Ajustes del Sistema > Privacidad y seguridad.
enum Paster {
    nonisolated(unsafe) private static var lastApp: NSRunningApplication?
    nonisolated(unsafe) private static var observer: NSObjectProtocol?

    /// Recuerda cuál fue la última app (que no sea esta) que estuvo en primer plano.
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
        let vKey: CGKeyCode = 9   // tecla V
        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
