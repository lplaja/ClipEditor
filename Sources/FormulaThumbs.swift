import SwiftUI
import WebKit
import AppKit

/// Genera miniaturas de las fórmulas con un WKWebView propio (fuera de pantalla),
/// una a una, y las guarda en memoria mientras la app está abierta.
@MainActor
final class FormulaThumbs: NSObject, WKNavigationDelegate {
    static let shared = FormulaThumbs()

    private let web: WKWebView
    private let window: NSWindow
    private var ready = false
    private var busy = false
    private var cache: [String: NSImage] = [:]
    private var pending: [(String, CheckedContinuation<NSImage?, Never>)] = []

    private override init() {
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 400),
                        configuration: WKWebViewConfiguration())
        window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 640, height: 400),
                          styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.contentView = web
        window.orderFrontRegardless()
        web.navigationDelegate = self
        if let url = Bundle.main.url(forResource: "formula", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            web.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        pump()
    }

    func image(for source: String) async -> NSImage? {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if let img = cache[s] { return img }
        return await withCheckedContinuation { cont in
            pending.append((s, cont))
            pump()
        }
    }

    private func pump() {
        guard ready, !busy, !pending.isEmpty else { return }
        busy = true
        let (src, cont) = pending.removeFirst()
        if let img = cache[src] {
            cont.resume(returning: img)
            busy = false
            pump()
            return
        }
        Task {
            let img = await render(src)
            if let img {
                if cache.count > 300 { cache.removeAll() }
                cache[src] = img
            }
            cont.resume(returning: img)
            busy = false
            pump()
        }
    }

    private static func js(_ s: String) -> String {
        guard let d = try? JSONEncoder().encode(s), let r = String(data: d, encoding: .utf8) else { return "\"\"" }
        return r
    }

    private func render(_ src: String) async -> NSImage? {
        let res = try? await web.evaluateJavaScript("renderTeX(\(Self.js(src)))")
        if let msg = res as? String, !msg.isEmpty { return nil }   // LaTeX con error: sin miniatura
        try? await Task.sleep(for: .milliseconds(120))
        guard let a = (try? await web.evaluateJavaScript("boxRect()")) as? [Double],
              a.count == 4, a[2] > 0, a[3] > 0 else { return nil }
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(x: a[0], y: a[1], width: a[2], height: a[3])
        cfg.snapshotWidth = NSNumber(value: a[2] * 2)
        return await withCheckedContinuation { cont in
            web.takeSnapshot(with: cfg) { image, _ in cont.resume(returning: image) }
        }
    }
}

/// Miniatura de una fórmula sobre fondo blanco (KaTeX dibuja en negro).
struct FormulaThumb: View {
    let source: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 54, alignment: .leading)
            } else {
                Color.clear.frame(height: 20)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.quaternary))
        .task(id: source) {
            image = await FormulaThumbs.shared.image(for: source)
        }
    }
}
