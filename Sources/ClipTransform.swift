import AppKit

enum ClipTransform: String, CaseIterable, Identifiable {
    case joinLines, uppercase, lowercase, titleCase, plainText, cleanSpaces, removeEmptyLines

    var id: String { rawValue }

    var title: String {
        switch self {
        case .joinLines: return "Join lines"
        case .uppercase: return "UPPERCASE"
        case .lowercase: return "lowercase"
        case .titleCase:     return "Title Case"
        case .plainText: return "Remove formatting"
        case .cleanSpaces:   return "Clean up spaces"
        case .removeEmptyLines:  return "Remove empty lines"
        }
    }

    /// Returns the transformed text, keeping the formatting (except for "Remove formatting").
    func apply(to input: NSAttributedString) -> NSAttributedString {
        let ms = NSMutableAttributedString(attributedString: input)

        func regex(_ pattern: String, _ template: String) {
            ms.mutableString.replaceOccurrences(
                of: pattern, with: template, options: .regularExpression,
                range: NSRange(location: 0, length: ms.length))
        }

        switch self {
        case .joinLines:
            // Words split with a hyphen at the end of a line (typical of PDFs) and line breaks.
            regex("(\\w)-[ \\t]*[\\r\\n]+[ \\t]*(\\w)", "$1$2")
            regex("[ \\t]*[\\r\\n]+[ \\t]*", " ")
        case .uppercase:
            mapRuns(ms) { $0.uppercased() }
        case .lowercase:
            mapRuns(ms) { $0.lowercased() }
        case .titleCase:
            mapRuns(ms) { $0.localizedCapitalized }
        case .plainText:
            return NSAttributedString(string: input.string, attributes: RichText.baseAttributes)
        case .cleanSpaces:
            regex("[ \\t]{2,}", " ")
            regex("[ \\t]+(?=[\\r\\n])", "")
            trimEnds(ms)
        case .removeEmptyLines:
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
