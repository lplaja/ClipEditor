import SwiftUI
import AppKit

// MARK: - Modelo de datos

struct Note: Identifiable, Equatable {
    let id: UUID
    var rtf: Data
    var text: String
    var modified: Date

    private var lines: [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    var title: String { lines.first ?? "Nota vacía" }
    var snippet: String { lines.dropFirst().first ?? "" }
    var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - Almacén: un fichero .rtf por nota

@MainActor
final class NotesStore: ObservableObject {
    static let shared = NotesStore()

    @Published private(set) var notes: [Note] = []
    /// Notas fijadas: salen arriba y no las borra "Borrar no fijados".
    @Published private(set) var pinned: Set<UUID> = [] {
        didSet { UserDefaults.standard.set(pinned.map(\.uuidString), forKey: "notes.pinned") }
    }
    /// Nota que está abierta en el editor; se recuerda entre pestañas y entre sesiones.
    @Published var openID: UUID? {
        didSet { UserDefaults.standard.set(openID?.uuidString, forKey: "notes.openID") }
    }

    private let dir: URL = {
        let d = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipEditor/Notes", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private init() {
        load()
        pinned = Set((UserDefaults.standard.stringArray(forKey: "notes.pinned") ?? []).compactMap { UUID(uuidString: $0) })
        openID = UserDefaults.standard.string(forKey: "notes.openID").flatMap { UUID(uuidString: $0) }
    }

    private func url(_ id: UUID) -> URL { dir.appendingPathComponent(id.uuidString + ".rtf") }

    private func load() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var result: [Note] = []
        for f in files where f.pathExtension == "rtf" {
            guard let id = UUID(uuidString: f.deletingPathExtension().lastPathComponent),
                  let data = try? Data(contentsOf: f),
                  let a = try? NSAttributedString(data: data,
                                                  options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                  documentAttributes: nil) else { continue }
            let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            result.append(Note(id: id, rtf: data, text: a.string, modified: date))
        }
        notes = result.sorted { $0.modified > $1.modified }
    }

    /// Crea una nota vacía y devuelve su id.
    func newNote() -> UUID {
        let id = UUID()
        let empty = NSAttributedString(string: "", attributes: RichText.baseAttributes)
        let data = RichText.rtf(from: empty) ?? Data()
        try? data.write(to: url(id), options: .atomic)
        notes.insert(Note(id: id, rtf: data, text: "", modified: Date()), at: 0)
        return id
    }

    func attributed(for id: UUID) -> NSAttributedString {
        guard let n = notes.first(where: { $0.id == id }),
              let a = try? NSAttributedString(data: n.rtf,
                                              options: [.documentType: NSAttributedString.DocumentType.rtf],
                                              documentAttributes: nil) else {
            return NSAttributedString(string: "", attributes: RichText.baseAttributes)
        }
        return a
    }

    /// Copia la nota (texto y formato) al portapapeles.
    func copyToPasteboard(_ id: UUID) {
        let a = attributed(for: id)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(a.string, forType: .string)
        if let rtf = RichText.rtf(from: a) { pb.setData(rtf, forType: .rtf) }
    }

    func update(_ id: UUID, attributed: NSAttributedString) {
        guard let i = notes.firstIndex(where: { $0.id == id }),
              let data = RichText.rtf(from: attributed) else { return }
        // Si no hay cambios reales, no tocamos nada (no cambia el orden por fecha).
        if notes[i].rtf == data { return }
        notes[i].rtf = data
        notes[i].text = attributed.string
        notes[i].modified = Date()
        try? data.write(to: url(id), options: .atomic)
        let n = notes.remove(at: i)
        notes.insert(n, at: 0)
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        notes.removeAll { $0.id == id }
        pinned.remove(id)
    }

    func togglePin(_ id: UUID) {
        if pinned.contains(id) { pinned.remove(id) } else { pinned.insert(id) }
    }

    func deleteUnpinned() {
        for n in notes where !pinned.contains(n.id) {
            try? FileManager.default.removeItem(at: url(n.id))
        }
        notes.removeAll { !pinned.contains($0.id) }
        if let o = openID, !notes.contains(where: { $0.id == o }) { openID = nil }
    }
}

// MARK: - Pestaña

struct NotesTab: View {
    @ObservedObject private var store = NotesStore.shared
    @State private var query = ""
    @State private var copiedID: UUID?

    private var visible: [Note] {
        let base = query.isEmpty ? store.notes
            : store.notes.filter { $0.text.localizedCaseInsensitiveContains(query) }
        return base.filter { store.pinned.contains($0.id) } + base.filter { !store.pinned.contains($0.id) }
    }

    var body: some View {
        if let id = store.openID, store.notes.contains(where: { $0.id == id }) {
            NoteEditorView(id: id) { store.openID = nil }
                .id(id)
        } else {
            list
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Buscar en las notas…", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button { store.openID = store.newNote() } label: { Label("Nueva", systemImage: "plus") }
                    .help("Crear una nota nueva")
            }
            .padding(8)
            Divider()

            if visible.isEmpty {
                Spacer()
                Text(store.notes.isEmpty ? "Aún no hay notas" : "Sin resultados")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { note in
                            HStack(spacing: 8) {
                                Button { store.openID = note.id } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(note.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .lineLimit(1)
                                        if !note.snippet.isEmpty {
                                            Text(note.snippet)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Text(note.modified.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button { store.togglePin(note.id) } label: {
                                    Image(systemName: store.pinned.contains(note.id) ? "pin.fill" : "pin")
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.primary)
                                .help(store.pinned.contains(note.id) ? "Quitar de fijadas" : "Fijar")

                                Button {
                                    store.copyToPasteboard(note.id)
                                    copiedID = note.id
                                    Task {
                                        try? await Task.sleep(for: .seconds(1.2))
                                        if copiedID == note.id { copiedID = nil }
                                    }
                                } label: {
                                    Image(systemName: copiedID == note.id ? "checkmark" : "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.primary)
                                .help("Copiar la nota al portapapeles")

                                Button { store.delete(note.id) } label: { Image(systemName: "trash") }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.primary)
                                    .help("Borrar nota")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(store.pinned.contains(note.id) ? Color.accentColor.opacity(0.08) : Color.clear)
                            Divider()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Editor de una nota (se guarda solo)

struct NoteEditorView: View {
    let id: UUID
    var onClose: () -> Void

    @ObservedObject private var store = NotesStore.shared
    @StateObject private var controller = EditorController()
    @State private var initial: NSAttributedString
    @State private var saveTask: Task<Void, Never>?
    @State private var copiedNotice = false

    init(id: UUID, onClose: @escaping () -> Void) {
        self.id = id
        self.onClose = onClose
        _initial = State(initialValue: NotesStore.shared.attributed(for: id))
    }

    private func saveNow() {
        saveTask?.cancel()
        let a = controller.currentIfAvailable() ?? initial
        if a.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.delete(id)          // una nota vacía no se conserva
        } else {
            store.update(id, attributed: a)
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { store.update(id, attributed: controller.currentIfAvailable() ?? initial) }
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button { saveNow(); onClose() } label: { Label("Notas", systemImage: "chevron.left") }
                Button { controller.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .help("Deshacer (Cmd+Z)")
                Button { controller.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .help("Rehacer (Mayús+Cmd+Z)")
                Spacer()
                Button { controller.toggleTrait(.boldFontMask) } label: { Image(systemName: "bold") }
                    .help("Negrita")
                Button { controller.toggleTrait(.italicFontMask) } label: { Image(systemName: "italic") }
                    .help("Cursiva")
                Button { controller.toggleUnderline() } label: { Image(systemName: "underline") }
                    .help("Subrayado")
                Button { controller.bulletList() } label: { Image(systemName: "list.bullet") }
                    .help("Lista con viñetas (sobre la selección o la línea actual)")
            }

            RichTextEditor(initial: initial, controller: controller, cursorKey: "note.\(id.uuidString)")
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))

            HStack(spacing: 6) {
                Menu("Transformar") {
                    ForEach(ClipTransform.allCases) { t in
                        Button(t.title) { controller.apply(t) }
                    }
                }
                .fixedSize()
                Spacer()
                if copiedNotice {
                    Text("Copiada al portapapeles").font(.caption).foregroundStyle(.secondary)
                }
                Button("Copiar nota") {
                    let a = controller.current()
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(a.string, forType: .string)
                    if let rtf = RichText.rtf(from: a) { pb.setData(rtf, forType: .rtf) }
                    copiedNotice = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.2))
                        copiedNotice = false
                    }
                }
                Button(role: .destructive) {
                    saveTask?.cancel()
                    store.delete(id)
                    onClose()
                } label: { Image(systemName: "trash") }
                    .help("Borrar nota")
            }
            .controlSize(.small)
        }
        .padding(10)
        .controlSize(.small)
        .onAppear { controller.onChange = { scheduleSave() } }
        .onDisappear { saveNow() }
    }
}
