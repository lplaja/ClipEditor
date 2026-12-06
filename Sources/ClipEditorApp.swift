import SwiftUI

@main
struct ClipEditorApp: App {
    // Se crea al arrancar la app (no al abrir el menú) para no perder copias.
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
