import SwiftUI
import AppKit
import Vision

// MARK: - Image operations

enum ImageOps {
    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func rotated(_ img: CGImage, clockwise: Bool) -> CGImage? {
        let w = img.width, h = img.height
        guard let ctx = context(h, w) else { return nil }
        if clockwise {
            ctx.translateBy(x: 0, y: CGFloat(w))
            ctx.rotate(by: -.pi / 2)
        } else {
            ctx.translateBy(x: CGFloat(h), y: 0)
            ctx.rotate(by: .pi / 2)
        }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func flipped(_ img: CGImage, horizontal: Bool) -> CGImage? {
        let w = img.width, h = img.height
        guard let ctx = context(w, h) else { return nil }
        if horizontal {
            ctx.translateBy(x: CGFloat(w), y: 0)
            ctx.scaleBy(x: -1, y: 1)
        } else {
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func resized(_ img: CGImage, factor: Double) -> CGImage? {
        let w = max(1, Int((Double(img.width) * factor).rounded()))
        let h = max(1, Int((Double(img.height) * factor).rounded()))
        guard let ctx = context(w, h) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// `s` is in normalized coordinates (0 to 1) with the origin at the top left.
    static func cropped(_ img: CGImage, normalized s: CGRect) -> CGImage? {
        let w = CGFloat(img.width), h = CGFloat(img.height)
        let r = CGRect(x: s.minX * w, y: s.minY * h, width: s.width * w, height: s.height * h)
            .integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard r.width >= 2, r.height >= 2 else { return nil }
        return img.cropping(to: r)
    }

    /// Recognizes the text in the image with Vision; calls `completion` on the main thread.
    static func recognizeText(_ img: CGImage, completion: @escaping (String) -> Void) {
        let request = VNRecognizeTextRequest { req, _ in
            let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
            // Vision uses a bottom-left origin: top to bottom = descending maxY.
            let lines = obs
                .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
                .compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n")
            DispatchQueue.main.async { completion(text) }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: img, options: [:])
            do { try handler.perform([request]) }
            catch { DispatchQueue.main.async { completion("") } }
        }
    }
}

// MARK: - Model

@MainActor
final class ImageEditorModel: ObservableObject {
    @Published private(set) var image: CGImage?
    @Published var busy = false
    private var undoStack: [CGImage] = []

    init(data: Data) {
        image = NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    var canUndo: Bool { !undoStack.isEmpty }

    func apply(_ op: (CGImage) -> CGImage?) {
        guard let current = image, let new = op(current) else { return }
        undoStack.append(current)
        image = new
    }

    func undo() {
        if let previous = undoStack.popLast() { image = previous }
    }

    func pngData() -> Data? {
        guard let image else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

// MARK: - View

struct ImageEditorView: View {
    @EnvironmentObject var store: ClipboardStore
    @StateObject private var model: ImageEditorModel
    @State private var selection: CGRect?   // normalized over the displayed image

    let item: ClipItem
    var onClose: () -> Void
    var onCopied: () -> Void
    var onNotice: (String) -> Void

    init(item: ClipItem, onClose: @escaping () -> Void,
         onCopied: @escaping () -> Void, onNotice: @escaping (String) -> Void) {
        self.item = item
        self.onClose = onClose
        self.onCopied = onCopied
        self.onNotice = onNotice
        _model = StateObject(wrappedValue: ImageEditorModel(data: item.imageData ?? Data()))
    }

    private var sizeLabel: String {
        guard let img = model.image else { return "" }
        return "\(img.width) × \(img.height) px"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { onClose() } label: { Label("Back", systemImage: "chevron.left") }
                Button { model.undo(); selection = nil } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!model.canUndo)
                    .help("Undo")
                Spacer()
                Button("Copy edited") { copyEdited() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
            }

            HStack(spacing: 6) {
                tool("rotate.left", "Rotate left") { ImageOps.rotated($0, clockwise: false) }
                tool("rotate.right", "Rotate right") { ImageOps.rotated($0, clockwise: true) }
                tool("arrow.left.and.right.righttriangle.left.righttriangle.right", "Flip horizontally") {
                    ImageOps.flipped($0, horizontal: true)
                }
                tool("arrow.up.and.down.righttriangle.up.righttriangle.down", "Flip vertically") {
                    ImageOps.flipped($0, horizontal: false)
                }
                Divider().frame(height: 16)
                Button { crop() } label: { Label("Crop", systemImage: "crop") }
                    .disabled(selection == nil)
                    .help("Drag over the image to choose what to keep")
                Menu("Size") {
                    ForEach([25, 50, 75, 150, 200], id: \.self) { p in
                        Button("\(p) %") {
                            model.apply { ImageOps.resized($0, factor: Double(p) / 100) }
                            selection = nil
                        }
                    }
                }
                .fixedSize()
                Spacer()
                Button { extractText() } label: { Label("Extract text", systemImage: "text.viewfinder") }
                    .disabled(model.busy || model.image == nil)
                    .help("Reads the text in the image and adds it to the history")
            }
            .controlSize(.small)

            if let img = model.image {
                CropPreview(image: img, selection: $selection)
                    .background(Color.gray.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            } else {
                Spacer()
                Text("Can't open the image").foregroundStyle(.secondary)
                Spacer()
            }

            Text(model.busy ? "Reading text…" : sizeLabel)
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(10)
    }

    private func tool(_ symbol: String, _ help: String,
                      _ op: @escaping (CGImage) -> CGImage?) -> some View {
        Button {
            model.apply(op)
            selection = nil
        } label: { Image(systemName: symbol) }
        .help(help)
    }

    private func crop() {
        guard let s = selection, s.width > 0.01, s.height > 0.01 else { return }
        model.apply { ImageOps.cropped($0, normalized: s) }
        selection = nil
    }

    private func copyEdited() {
        guard let png = model.pngData() else {
            onNotice("Couldn't generate the image")
            return
        }
        store.saveEditedImage(item.id, png: png)
        onCopied()
    }

    private func extractText() {
        guard let img = model.image else { return }
        model.busy = true
        ImageOps.recognizeText(img) { text in
            model.busy = false
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                onNotice("No text found in the image")
            } else {
                store.addText(clean)
                onNotice("Text extracted and added to the history")
                onClose()
            }
        }
    }
}

// MARK: - Preview with crop selection

struct CropPreview: View {
    let image: CGImage
    @Binding var selection: CGRect?

    var body: some View {
        GeometryReader { geo in
            let iw = CGFloat(image.width), ih = CGFloat(image.height)
            let scale = min(geo.size.width / iw, geo.size.height / ih)
            let dw = iw * scale, dh = ih * scale
            let ox = (geo.size.width - dw) / 2, oy = (geo.size.height - dh) / 2

            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: dw, height: dh)
                    .offset(x: ox, y: oy)

                if let s = selection {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.18))
                        .overlay(
                            Rectangle().strokeBorder(Color.accentColor,
                                                     style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                        )
                        .frame(width: s.width * dw, height: s.height * dh)
                        .offset(x: ox + s.minX * dw, y: oy + s.minY * dh)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { v in
                        func clamp(_ p: CGPoint) -> CGPoint {
                            CGPoint(x: min(max(p.x, ox), ox + dw), y: min(max(p.y, oy), oy + dh))
                        }
                        let a = clamp(v.startLocation), b = clamp(v.location)
                        selection = CGRect(x: (min(a.x, b.x) - ox) / dw,
                                           y: (min(a.y, b.y) - oy) / dh,
                                           width: abs(a.x - b.x) / dw,
                                           height: abs(a.y - b.y) / dh)
                    }
            )
        }
    }
}
