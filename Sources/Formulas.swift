import SwiftUI
import AppKit

// MARK: - Modelo de datos

struct SavedFormula: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var source = ""
    var modified = Date()
    var pinned = false

    enum CodingKeys: String, CodingKey { case id, name, source, modified, pinned }

    private var sourceLines: [String] {
        source.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var title: String { cleanName.isEmpty ? (sourceLines.first ?? "Fórmula vacía") : cleanName }
    var snippet: String {
        cleanName.isEmpty ? (sourceLines.dropFirst().first ?? "") : (sourceLines.first ?? "")
    }
    var isBlank: Bool {
        cleanName.isEmpty && source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

extension SavedFormula {
    /// Tolerante: los ficheros guardados antes de existir "fijar" no traen ese campo.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        modified = try c.decodeIfPresent(Date.self, forKey: .modified) ?? Date()
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }
}

// MARK: - Almacén (un solo JSON)

@MainActor
final class FormulasStore: ObservableObject {
    static let shared = FormulasStore()

    @Published private(set) var formulas: [SavedFormula] = []
    /// Fórmula abierta en el editor; se recuerda entre pestañas y entre sesiones.
    @Published var openID: UUID? {
        didSet { UserDefaults.standard.set(openID?.uuidString, forKey: "formulas.openID") }
    }

    private let fileURL: URL = {
        let d = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipEditor", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("formulas.json")
    }()
    private var saveTask: Task<Void, Never>?

    private init() {
        if let d = try? Data(contentsOf: fileURL),
           let arr = try? JSONDecoder().decode([SavedFormula].self, from: d) {
            formulas = arr
        } else if let old = UserDefaults.standard.string(forKey: "formula.source"),
                  !old.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Migración: la fórmula suelta de la versión anterior pasa a ser la primera de la lista.
            formulas = [SavedFormula(source: old)]
        }
        openID = UserDefaults.standard.string(forKey: "formulas.openID").flatMap { UUID(uuidString: $0) }
    }

    func newFormula(source: String = "") -> UUID {
        let f = SavedFormula(source: source)
        formulas.insert(f, at: 0)
        scheduleSave()
        return f.id
    }

    func update(_ id: UUID, source: String, name: String) {
        guard let i = formulas.firstIndex(where: { $0.id == id }) else { return }
        if formulas[i].source == source && formulas[i].name == name { return }
        formulas[i].source = source
        formulas[i].name = name
        formulas[i].modified = Date()
        let f = formulas.remove(at: i)
        formulas.insert(f, at: 0)
        scheduleSave()
    }

    func togglePin(_ id: UUID) {
        guard let i = formulas.firstIndex(where: { $0.id == id }) else { return }
        formulas[i].pinned.toggle()
        scheduleSave()
    }

    func deleteUnpinned() {
        formulas.removeAll { !$0.pinned }
        if let o = openID, !formulas.contains(where: { $0.id == o }) { openID = nil }
        scheduleSave()
    }

    func delete(_ id: UUID) {
        formulas.removeAll { $0.id == id }
        if openID == id { openID = nil }
        scheduleSave()
    }

    /// Una fórmula que se deja completamente vacía no se conserva.
    func discardIfEmpty(_ id: UUID) {
        if let f = formulas.first(where: { $0.id == id }), f.isBlank { delete(id) }
    }

    func copyLatex(_ id: UUID) {
        guard let f = formulas.first(where: { $0.id == id }) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(f.source, forType: .string)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { flush() }
        }
    }

    func flush() {
        saveTask?.cancel()
        if let d = try? JSONEncoder().encode(formulas) {
            try? d.write(to: fileURL, options: .atomic)
        }
    }
}

// MARK: - Pestaña: lista o editor

struct FormulaTab: View {
    @ObservedObject private var store = FormulasStore.shared

    var body: some View {
        if let id = store.openID, store.formulas.contains(where: { $0.id == id }) {
            FormulaEditorView(id: id) { store.openID = nil }
                .id(id)
        } else {
            FormulaListView()
        }
    }
}

struct FormulaListView: View {
    @ObservedObject private var store = FormulasStore.shared
    @State private var query = ""
    @State private var copiedID: UUID?

    private var visible: [SavedFormula] {
        let base = query.isEmpty ? store.formulas
            : store.formulas.filter {
                $0.source.localizedCaseInsensitiveContains(query)
                || $0.name.localizedCaseInsensitiveContains(query)
            }
        return base.filter(\.pinned) + base.filter { !$0.pinned }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Buscar en las fórmulas…", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button {
                    let id = store.newFormula()
                    FormulaModel.shared.source = ""
                    store.openID = id
                } label: { Label("Nueva", systemImage: "plus") }
                    .help("Crear una fórmula nueva")
            }
            .padding(8)
            Divider()

            if visible.isEmpty {
                Spacer()
                Text(store.formulas.isEmpty ? "Aún no hay fórmulas" : "Sin resultados")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { f in
                            HStack(spacing: 8) {
                                Button {
                                    FormulaModel.shared.source = f.source
                                    store.openID = f.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(f.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .lineLimit(1)
                                        FormulaThumb(source: f.source)
                                            .padding(.vertical, 2)
                                        Text(f.modified.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button { store.togglePin(f.id) } label: {
                                    Image(systemName: f.pinned ? "pin.fill" : "pin")
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.primary)
                                .help(f.pinned ? "Quitar de fijadas" : "Fijar")

                                Button {
                                    store.copyLatex(f.id)
                                    copiedID = f.id
                                    Task {
                                        try? await Task.sleep(for: .seconds(1.2))
                                        if copiedID == f.id { copiedID = nil }
                                    }
                                } label: {
                                    Image(systemName: copiedID == f.id ? "checkmark" : "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.primary)
                                .help("Copiar el LaTeX al portapapeles")

                                Button { store.delete(f.id) } label: { Image(systemName: "trash") }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.primary)
                                    .help("Borrar fórmula")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(f.pinned ? Color.accentColor.opacity(0.08) : Color.clear)
                            Divider()
                        }
                    }
                }
            }
        }
    }
}
