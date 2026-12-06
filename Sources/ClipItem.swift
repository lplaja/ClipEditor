import AppKit

struct ClipItem: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case text, image }

    var id = UUID()
    var date = Date()
    var pinned = false
    var kind: Kind
    var text: String = ""        // texto plano (también sirve para buscar)
    var rtf: Data? = nil         // formato enriquecido, si lo había
    var imageData: Data? = nil   // PNG, solo para imágenes
}

enum RichText {
    static let baseFont = NSFont.systemFont(ofSize: 13)
    static let baseAttributes: [NSAttributedString.Key: Any] = [
        .font: baseFont,
        .foregroundColor: NSColor.black
    ]

    static func attributed(from item: ClipItem) -> NSAttributedString {
        if let rtf = item.rtf,
           let a = try? NSAttributedString(data: rtf,
                                           options: [.documentType: NSAttributedString.DocumentType.rtf],
                                           documentAttributes: nil) {
            return a
        }
        return NSAttributedString(string: item.text, attributes: baseAttributes)
    }

    static func rtf(from a: NSAttributedString) -> Data? {
        try? a.data(from: NSRange(location: 0, length: a.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }
}

@MainActor
enum Thumbs {
    private static let cache = NSCache<NSUUID, NSImage>()

    static func image(for item: ClipItem) -> NSImage? {
        let key = item.id as NSUUID
        if let c = cache.object(forKey: key) { return c }
        guard let d = item.imageData, let img = NSImage(data: d) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}
