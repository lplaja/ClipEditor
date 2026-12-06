import SwiftUI
import WebKit
import AppKit

// MARK: - Modelo (el WKWebView vive aquí para no recargarse al cambiar de pestaña)

@MainActor
final class FormulaModel: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = FormulaModel()

    private static let defaultSource = """
    \\begin{align}
      i\\hbar\\,\\partial_t \\psi &= \\hat H \\psi \\\\
      \\hat H &= -\\frac{\\hbar^2}{2m}\\nabla^2 + V
    \\end{align}
    """

    @Published var source: String = UserDefaults.standard.string(forKey: "formula.source")
        ?? FormulaModel.defaultSource {
        didSet {
            UserDefaults.standard.set(source, forKey: "formula.source")
            scheduleRender()
        }
    }
    @Published var error: String?
    @Published var toast: String?

    let webView: WKWebView
    private var ready = false
    private var renderTask: Task<Void, Never>?

    private override init() {
        webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        super.init()
        webView.navigationDelegate = self
        if let url = Bundle.main.url(forResource: "formula", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            webView.loadHTMLString(html, baseURL: nil)
        } else {
            error = "No se encuentra formula.html en la app (¿lo añadiste al target?)"
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        render()
    }

    private static func js(_ s: String) -> String {
        guard let d = try? JSONEncoder().encode(s), let r = String(data: d, encoding: .utf8) else { return "\"\"" }
        return r
    }

    private func scheduleRender() {
        renderTask?.cancel()
        renderTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { render() }
        }
    }

    func render() {
        guard ready else { return }
        webView.evaluateJavaScript("renderTeX(\(Self.js(source)))") { [weak self] res, _ in
            let msg = (res as? String) ?? ""
            self?.error = msg.isEmpty ? nil : msg
        }
    }

    // MARK: Copiar

    private func flash(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if toast == text { toast = nil }
        }
    }

    func copyLatex() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(source, forType: .string)
        flash("LaTeX copiado")
    }

    func copyMathML() {
        webView.evaluateJavaScript("mathml(\(Self.js(source)))") { [weak self] res, _ in
            guard let self, let ml = res as? String else { return }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(ml, forType: .string)
            pb.setString(ml, forType: NSPasteboard.PasteboardType("application/mathml+xml"))
            self.flash("MathML copiado")
        }
    }

    /// Copia como imagen la parte visible de la fórmula (si es muy grande, se recorta).
    func copyImage() {
        webView.evaluateJavaScript("boxRect()") { [weak self] res, _ in
            guard let self, let a = res as? [Double], a.count == 4, a[2] > 0, a[3] > 0 else { return }
            let cfg = WKSnapshotConfiguration()
            cfg.rect = CGRect(x: a[0], y: a[1], width: a[2], height: a[3])
            cfg.snapshotWidth = NSNumber(value: a[2] * 3)   // 3x para que salga nítida
            self.webView.takeSnapshot(with: cfg) { image, _ in
                guard let image else { return }
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.writeObjects([image])
                self.flash("Imagen copiada")
            }
        }
    }

    // MARK: Plantillas

    static let templates: [(String, String)] = [
        ("equation", "\\begin{equation}\n  E = mc^2\n\\end{equation}"),
        ("align", "\\begin{align}\n  a &= b + c \\\\\n  d &= e + f\n\\end{align}"),
        ("align* (sin número)", "\\begin{align*}\n  a &= b + c \\\\\n  d &= e + f\n\\end{align*}"),
        ("gather", "\\begin{gather}\n  a = b \\\\\n  c = d\n\\end{gather}"),
        ("cases", "f(x) = \\begin{cases}\n  1 & x > 0 \\\\\n  0 & x \\le 0\n\\end{cases}"),
        ("matriz (pmatrix)", "\\begin{pmatrix}\n  a & b \\\\\n  c & d\n\\end{pmatrix}"),
        ("array", "\\begin{array}{c|cc}\n   & A & B \\\\ \\hline\n  1 & x & y \\\\\n  2 & z & w\n\\end{array}"),
        ("tabular (se pasa a array)", "\\begin{tabular}{lcr}\n  \\hline\n  a & b & c \\\\ \\hline\n  1 & 2 & 3 \\\\\n  4 & 5 & 6 \\\\ \\hline\n\\end{tabular}")
    ]
}

// MARK: - Pestaña

struct FormulaEditorView: View {
    let id: UUID
    var onClose: () -> Void

    @ObservedObject private var model = FormulaModel.shared
    @ObservedObject private var store = FormulasStore.shared
    @State private var name: String

    init(id: UUID, onClose: @escaping () -> Void) {
        self.id = id
        self.onClose = onClose
        _name = State(initialValue: FormulasStore.shared.formulas.first { $0.id == id }?.name ?? "")
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    store.discardIfEmpty(id)
                    store.flush()
                    onClose()
                } label: { Label("Fórmulas", systemImage: "chevron.left") }
                TextField("Nombre (opcional)", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Text("LaTeX").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Menu("Plantilla (reemplaza el texto)") {
                    ForEach(FormulaModel.templates, id: \.0) { t in
                        Button(t.0) { model.source = t.1 }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            CodeEditor(text: $model.source, cursorKey: "formula.\(id.uuidString)")
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))

            FormulaWebView(webView: model.webView)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))

            if let e = model.error {
                Text(e)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button("Copiar LaTeX") { model.copyLatex() }
                Button("Copiar imagen") { model.copyImage() }
                Button("Copiar MathML") { model.copyMathML() }
                Spacer()
                if let t = model.toast {
                    Text(t).font(.caption).foregroundStyle(.secondary)
                }
            }
            .controlSize(.small)
        }
        .padding(10)
        .onAppear {
            if let f = store.formulas.first(where: { $0.id == id }) { model.source = f.source }
        }
        .onChange(of: model.source) { newValue in
            store.update(id, source: newValue, name: name)
        }
        .onChange(of: name) { newValue in
            store.update(id, source: model.source, name: newValue)
        }
        .onDisappear {
            store.discardIfEmpty(id)
            store.flush()
        }
    }
}

struct FormulaWebView: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

// MARK: - Editor de código (texto plano, sin sustituciones automáticas)

struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    var cursorKey: String? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let tv = scroll.documentView as! NSTextView
        tv.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.string = text
        tv.delegate = context.coordinator
        if let key = cursorKey {
            CursorMemory.restore(tv, id: key, saved: CursorMemory.saved(key))
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let tv = scroll.documentView as! NSTextView
        if tv.string != text { tv.string = text }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        private let undo = UndoManager()
        init(_ parent: CodeEditor) { self.parent = parent }
        func undoManager(for view: NSTextView) -> UndoManager? { undo }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let key = parent.cursorKey, let tv = notification.object as? NSTextView else { return }
            CursorMemory.save(key, range: tv.selectedRange())
        }
        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}
