import AppKit

enum ClipTransform: String, CaseIterable, Identifiable {
    case unirLineas, mayusculas, minusculas, titulo, sinFormato, espacios, sinVacias

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unirLineas: return "Unir líneas"
        case .mayusculas: return "MAYÚSCULAS"
        case .minusculas: return "minúsculas"
        case .titulo:     return "Tipo Título"
        case .sinFormato: return "Quitar formato"
        case .espacios:   return "Limpiar espacios"
        case .sinVacias:  return "Quitar líneas vacías"
        }
    }

    /// Devuelve el texto transformado conservando el formato (salvo en "Quitar formato").
    func apply(to input: NSAttributedString) -> NSAttributedString {
        let ms = NSMutableAttributedString(attributedString: input)

        func regex(_ pattern: String, _ template: String) {
            ms.mutableString.replaceOccurrences(
                of: pattern, with: template, options: .regularExpression,
                range: NSRange(location: 0, length: ms.length))
        }

        switch self {
        case .unirLineas:
            // Palabras partidas con guion al final de línea (típico de PDFs) y saltos de línea.
            regex("(\\w)-[ \\t]*[\\r\\n]+[ \\t]*(\\w)", "$1$2")
            regex("[ \\t]*[\\r\\n]+[ \\t]*", " ")
        case .mayusculas:
            mapRuns(ms) { $0.uppercased() }
        case .minusculas:
            mapRuns(ms) { $0.lowercased() }
        case .titulo:
            mapRuns(ms) { $0.localizedCapitalized }
        case .sinFormato:
            return NSAttributedString(string: input.string, attributes: RichText.baseAttributes)
        case .espacios:
            regex("[ \\t]{2,}", " ")
            regex("[ \\t]+(?=[\\r\\n])", "")
            trimEnds(ms)
        case .sinVacias:
            regex("[\\r\\n]([ \\t]*[\\r\\n])+", "\n")
        }
        return ms
    }

    private func mapRuns(_ ms: NSMutableAttributedString, _ f: (String) -> String) {
        var runs: [(NSRange, [NSAttributedString.Key: Any])] = []
        ms.enumerateAttributes(in: NSRange(location: 0, length: ms.length), options: []) { attrs, range, _ in
            runs.append((range, attrs))
        }
        for (range, attrs) in runs.reversed() {
            let s = (ms.string as NSString).substring(with: range)
            ms.replaceCharacters(in: range, with: NSAttributedString(string: f(s), attributes: attrs))
        }
    }

    private func trimEnds(_ ms: NSMutableAttributedString) {
        let ws = CharacterSet.whitespacesAndNewlines
        while ms.length > 0, let u = ms.string.unicodeScalars.last, ws.contains(u) {
            ms.deleteCharacters(in: NSRange(location: ms.length - 1, length: 1))
        }
        while ms.length > 0, let u = ms.string.unicodeScalars.first, ws.contains(u) {
            ms.deleteCharacters(in: NSRange(location: 0, length: 1))
        }
    }
}
