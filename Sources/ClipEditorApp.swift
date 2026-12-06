import SwiftUI

@main
struct ClipEditorApp: App {
    // Created when the app launches (not when the menu opens) so no copies are missed.
    private let store = ClipboardStore.shared

    init() {
        EditShortcuts.install()
        Paster.startTracking()
    }

    var body: some Scene {
        MenuBarExtra("ClipEditor", systemImage: "doc.on.clipboard") {
            ContentView()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
    }
}
