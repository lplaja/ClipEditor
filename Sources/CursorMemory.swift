import AppKit

/// Recuerda dónde dejó el cursor cada nota o fórmula (también entre sesiones).
enum CursorMemory {
    private static let key = "cursor.positions"

    private static var all: [String: [Int]] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: [Int]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func save(_ id: String, range: NSRange) {
        var a = all
        a[id] = [range.location, range.length]
        all = a
    }

    static func saved(_ id: String) -> NSRange? {
        guard let v = all[id], v.count == 2 else { return nil }
        return NSRange(location: v[0], length: v[1])
    }

    /// Deja el cursor donde estaba (o al principio si es nuevo) y da el foco al editor.
    @MainActor
    static func restore(_ tv: NSTextView, id: String, saved: NSRange?) {
        DispatchQueue.main.async {
            let len = (tv.string as NSString).length
            var r = saved ?? NSRange(location: 0, length: 0)
            r.location = min(r.location, len)
            r.length = min(r.length, len - r.location)
            tv.window?.makeFirstResponder(tv)
            tv.setSelectedRange(r)
            tv.scrollRangeToVisible(r)
        }
    }
}
