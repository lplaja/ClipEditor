import SwiftUI
import AppKit

// MARK: - Main screen

struct ContentView: View {
    @EnvironmentObject var store: ClipboardStore
    @State private var query = ""
    @State private var editingID: UUID?
    @AppStorage("lastTab") private var tab: Tab = .history
    @State private var toast: String?
    @State private var launchAtLogin = AutoStart.isEnabled
    @State private var confirmingClear = false
    @ObservedObject private var notesStore = NotesStore.shared
    @ObservedObject private var formulasStore = FormulasStore.shared

    enum Tab: String { case history, formulas, notes }

    /// Shows a notice for a moment and, if asked, closes the panel afterwards.
    private func flash(_ text: String, close: Bool = false, seconds: Double = 0.9) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            toast = nil
            if close { NSApp.keyWindow?.close() }
        }
    }

    private func copyItem(_ id: UUID) {
        store.copyBack(id)
        flash("Copied to clipboard", close: true)
    }

    private func pasteItem(_ id: UUID) {
        store.copyBack(id)
        if Paster.isTrusted(prompt: true) {
            NSApp.keyWindow?.close()
            Paster.pasteIntoPreviousApp()
        } else {
            flash("Copied. To paste directly, allow ClipEditor in Accessibility settings", seconds: 3.5)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let id = editingID, let item = store.items.first(where: { $0.id == id }) {
                Group {
                    if item.kind == .image {
                        ImageEditorView(item: item,
                                        onClose: { editingID = nil },
                                        onCopied: {
                                            editingID = nil
                                            flash("Copied to clipboard", close: true)
                                        },
                                        onNotice: { flash($0, seconds: 1.8) })
                    } else {
                        EditorView(item: item,
                                   onClose: { editingID = nil },
                                   onCopied: {
                                       editingID = nil
                                       flash("Copied to clipboard", close: true)
                                   })
                    }
                }
                .id(id)
            } else {
                HStack(spacing: 8) {
                    Picker("", selection: $tab) {
                        Text("History").tag(Tab.history)
                        Text("Formulas").tag(Tab.formulas)
                        Text("Notes").tag(Tab.notes)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Button { About.show() } label: { Image(systemName: "info.circle") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.primary)
                        .help("About ClipEditor")
                }
                .padding(8)
                Divider()

                Group {
                    switch tab {
                    case .history: listView
                    case .formulas:  FormulaTab()
                    case .notes:     NotesTab()
                    }
                }
                .frame(maxHeight: .infinity)

                if showFooter {
                    Divider()
                    footer
                }
            }
        }
        .frame(width: 440, height: 560)
        .onChange(of: tab) { _ in confirmingClear = false }
        .overlay(alignment: .bottom) {
            if let t = toast {
                Text(t)
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 56)
                    .transition(.opacity)
            }
        }
    }

    private var visible: [ClipItem] {
        let filtered = store.items.filter {
            query.isEmpty || $0.text.localizedCaseInsensitiveContains(query)
        }
        return filtered.filter(\.pinned) + filtered.filter { !$0.pinned }
    }

    private var listView: some View {
        VStack(spacing: 0) {
            TextField("Search…", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(8)
            Divider()

            if visible.isEmpty {
                Spacer()
                Text("Nothing copied yet").foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { item in
                            ClipRow(item: item,
                                    onCopy: { copyItem(item.id) },
                                    onPaste: { pasteItem(item.id) },
                                    onEdit: { editingID = item.id },
                                    onFormula: {
                                        let id = FormulasStore.shared.newFormula(source: item.text)
                                        FormulaModel.shared.source = item.text
                                        FormulasStore.shared.openID = id
                                        tab = .formulas
                                    })
                            Divider()
                        }
                    }
                }
            }
        }
    }

    // MARK: Common footer (History, Formulas and Notes)

    private var showFooter: Bool {
        switch tab {
        case .history:
            return true
        case .notes:
            if let id = notesStore.openID, notesStore.notes.contains(where: { $0.id == id }) { return false }
            return true
        case .formulas:
            if let id = formulasStore.openID, formulasStore.formulas.contains(where: { $0.id == id }) { return false }
            return true
        }
    }

    private var countLabel: String {
        switch tab {
        case .history: return "\(store.items.count)/\(ClipboardStore.maxItems)"
        case .notes:     return "\(notesStore.notes.count) notes"
        case .formulas:  return "\(formulasStore.formulas.count) formulas"
        }
    }

    /// In all three tabs it asks for a second press (it cannot be undone).
    private func clearUnpinned() {
        guard confirmingClear else {
            confirmingClear = true
            Task {
                try? await Task.sleep(for: .seconds(3))
                confirmingClear = false
            }
            return
        }
        confirmingClear = false
        switch tab {
        case .history: store.clearUnpinned()
        case .notes:     notesStore.deleteUnpinned()
        case .formulas:  formulasStore.deleteUnpinned()
        }
    }

    private var footer: some View {
        HStack {
            Text(countLabel)
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Toggle("Open at login", isOn: Binding(
                get: { launchAtLogin },
                set: { on in
                    do {
                        try AutoStart.set(on)
                        launchAtLogin = on
                    } catch {
                        launchAtLogin = AutoStart.isEnabled
                        flash("Couldn't change the login setting", seconds: 1.5)
                    }
                }))
                .toggleStyle(.checkbox)
                .font(.caption)
            Button(confirmingClear ? "Sure? Press again" : "Delete unpinned") {
                clearUnpinned()
            }
            Button("Quit") {
                store.saveNow()
                FormulasStore.shared.flush()
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(.link)
        .padding(8)
        .onChange(of: tab) { _ in confirmingClear = false }
    }
}

// MARK: - Row

struct ClipRow: View {
    @EnvironmentObject var store: ClipboardStore
    let item: ClipItem
    var onCopy: () -> Void
    var onPaste: () -> Void
    var onEdit: () -> Void
    var onFormula: () -> Void

    @State private var expanded = false

    private var looksLikeLaTeX: Bool {
        item.kind == .text &&
        item.text.range(of: "\\\\(begin|frac|[a-zA-Z]{2,})|\\$[^$]+\\$", options: .regularExpression) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // A click on the content only expands or collapses it; it copies nothing.
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            } label: {
                HStack {
                    content
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button(action: onCopy) { Label("Copy", systemImage: "doc.on.doc") }
                    .buttonStyle(.bordered)
                    .help("Copy to clipboard")
                Button(action: onPaste) { Label("Paste", systemImage: "arrow.down.doc") }
                    .buttonStyle(.bordered)
                    .help("Paste directly into the app you were using")
                Spacer()
                // .primary = white in dark mode, black in light mode
                if looksLikeLaTeX {
                    Button(action: onFormula) { Image(systemName: "function") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.primary)
                        .help("View as formula")
                }
                Button(action: onEdit) { Image(systemName: "pencil") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .help("Edit")
                Button { store.togglePin(item.id) } label: {
                    Image(systemName: item.pinned ? "pin.fill" : "pin")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.primary)
                .help(item.pinned ? "Unpin" : "Pin")
                Button { store.delete(item.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .help("Delete")
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(item.pinned ? Color.accentColor.opacity(0.08) : Color.clear)
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .text:
            Text(item.text)
                .font(.system(size: 12))
                .lineLimit(expanded ? 14 : 3)
                .multilineTextAlignment(.leading)
        case .image:
            if let img = Thumbs.image(for: item) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: expanded ? 240 : 60)
            } else {
                Text("Image")
            }
        }
    }
}

// MARK: - Text editor

struct EditorView: View {
    @EnvironmentObject var store: ClipboardStore
    @StateObject private var controller = EditorController()
    let item: ClipItem
    var onClose: () -> Void
    var onCopied: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { onClose() } label: { Label("Back", systemImage: "chevron.left") }
                Button { controller.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .help("Undo (Cmd+Z)")
                Button { controller.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .help("Redo (Shift+Cmd+Z)")
                Spacer()
                Button("Copy edited") {
                    store.saveEdited(item.id, attributed: controller.current())
                    onCopied()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
            }

            RichTextEditor(initial: RichText.attributed(from: item), controller: controller)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))

            Text("Transformations (on the selection, or on everything if nothing is selected)")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 6)], spacing: 6) {
                ForEach(ClipTransform.allCases) { t in
                    Button(t.title) { controller.apply(t) }
                        .controlSize(.small)
                }
            }
        }
        .padding(10)
    }
}

@MainActor
final class EditorController: ObservableObject {
    weak var textView: NSTextView?
    /// Our own, so undo works even though the menu bar panel does not have one.
    let undoManager = UndoManager()
    /// Called every time the text changes (to save automatically).
    var onChange: (() -> Void)?
    /// Last copy of the text, in case the view no longer exists when saving.
    var snapshot: NSAttributedString?

    func undo() { undoManager.undo() }
    func redo() { undoManager.redo() }

    func current() -> NSAttributedString {
        textView?.attributedString() ?? snapshot ?? NSAttributedString()
    }

    func currentIfAvailable() -> NSAttributedString? {
        textView?.attributedString() ?? snapshot
    }

    func toggleTrait(_ trait: NSFontTraitMask) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let fm = NSFontManager.shared
        let range = tv.selectedRange()
        if range.length == 0 {
            let font = (tv.typingAttributes[.font] as? NSFont) ?? RichText.baseFont
            let has = fm.traits(of: font).contains(trait)
            tv.typingAttributes[.font] = has ? fm.convert(font, toNotHaveTrait: trait)
                                             : fm.convert(font, toHaveTrait: trait)
            return
        }
        let first = (storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont) ?? RichText.baseFont
        let has = fm.traits(of: first).contains(trait)
        guard tv.shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range) { value, r, _ in
            let f = (value as? NSFont) ?? RichText.baseFont
            storage.addAttribute(.font,
                                 value: has ? fm.convert(f, toNotHaveTrait: trait) : fm.convert(f, toHaveTrait: trait),
                                 range: r)
        }
        storage.endEditing()
        tv.didChangeText()
    }

    func toggleUnderline() {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        if range.length == 0 {
            let cur = (tv.typingAttributes[.underlineStyle] as? Int) ?? 0
            tv.typingAttributes[.underlineStyle] = cur == 0 ? NSUnderlineStyle.single.rawValue : 0
            return
        }
        let cur = (storage.attribute(.underlineStyle, at: range.location, effectiveRange: nil) as? Int) ?? 0
        guard tv.shouldChangeText(in: range, replacementString: nil) else { return }
        if cur == 0 {
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        } else {
            storage.removeAttribute(.underlineStyle, range: range)
        }
        tv.didChangeText()
    }

    /// Adds or removes "• " at the start of the selected lines (or the current line).
    func bulletList() {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let ns = storage.string as NSString
        let lineRange = ns.lineRange(for: tv.selectedRange())
        var lines = ns.substring(with: lineRange).components(separatedBy: "\n")
        let nonEmpty = lines.filter { !$0.isEmpty }
        let allBulleted = !nonEmpty.isEmpty && nonEmpty.allSatisfy { $0.hasPrefix("• ") }
        lines = lines.map { l in
            l.isEmpty && lines.count > 1 ? l : (allBulleted ? String(l.dropFirst(2)) : "• " + l)
        }
        let new = lines.joined(separator: "\n")
        let attrs: [NSAttributedString.Key: Any] = storage.length > 0
            ? storage.attributes(at: min(lineRange.location, storage.length - 1), effectiveRange: nil)
            : tv.typingAttributes
        guard tv.shouldChangeText(in: lineRange, replacementString: new) else { return }
        storage.replaceCharacters(in: lineRange, with: NSAttributedString(string: new, attributes: attrs))
        tv.didChangeText()
    }

    func apply(_ t: ClipTransform) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let sel = tv.selectedRange()
        let range = sel.length > 0 ? sel : NSRange(location: 0, length: storage.length)
        let result = t.apply(to: storage.attributedSubstring(from: range))
        if tv.shouldChangeText(in: range, replacementString: result.string) {
            storage.replaceCharacters(in: range, with: result)
            tv.didChangeText()   // registers the change so Cmd+Z can undo it
        }
    }
}

struct RichTextEditor: NSViewRepresentable {
    let initial: NSAttributedString
    let controller: EditorController
    /// If given, the cursor position is remembered and restored (and the editor gets focus on open).
    var cursorKey: String? = nil

    func makeCoordinator() -> Coordinator { Coordinator(controller, cursorKey: cursorKey) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let controller: EditorController
        let cursorKey: String?
        init(_ controller: EditorController, cursorKey: String?) {
            self.controller = controller
            self.cursorKey = cursorKey
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let key = cursorKey, let tv = notification.object as? NSTextView else { return }
            CursorMemory.save(key, range: tv.selectedRange())
        }
        func undoManager(for view: NSTextView) -> UndoManager? { controller.undoManager }
        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            controller.snapshot = NSAttributedString(attributedString: tv.attributedString())
            controller.onChange?()
        }
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let tv = scroll.documentView as! NSTextView
        tv.isRichText = true
        tv.isEditable = true
        tv.allowsUndo = true
        tv.importsGraphics = false
        tv.textContainerInset = NSSize(width: 6, height: 6)
        // Fixed light background: text copied from the web often comes in black.
        tv.appearance = NSAppearance(named: .aqua)
        tv.drawsBackground = true
        tv.backgroundColor = .white
        tv.insertionPointColor = .black
        tv.textStorage?.setAttributedString(initial)
        if initial.length == 0 { tv.typingAttributes = RichText.baseAttributes }
        controller.textView = tv
        tv.delegate = context.coordinator
        if let key = cursorKey {
            CursorMemory.restore(tv, id: key, saved: CursorMemory.saved(key))
        }
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}

// MARK: - Editing shortcuts (a menu bar app has no Edit menu)

@MainActor
enum EditShortcuts {
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains(.command), !flags.contains(.option), !flags.contains(.control),
                  let tv = NSApp.keyWindow?.firstResponder as? NSTextView,
                  let key = event.charactersIgnoringModifiers?.lowercased() else { return event }
            switch key {
            case "z":
                if flags.contains(.shift) { tv.undoManager?.redo() } else { tv.undoManager?.undo() }
            case "a": tv.selectAll(nil)
            case "c": tv.copy(nil)
            case "x": tv.cut(nil)
            case "v": tv.paste(nil)
            default: return event
            }
            return nil
        }
    }
}

// MARK: - About

enum About {
    /// Yellow button with a cup and "Buy me a coffee".
    private static func coffeeButtonImage() -> NSImage {
        let size = NSSize(width: 170, height: 34)
        return NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            NSColor(srgbRed: 1.0, green: 0.867, blue: 0.0, alpha: 1).setFill()
            path.fill()
            NSColor.black.setStroke()
            path.lineWidth = 1.5
            path.stroke()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.black
            ]
            let str = NSAttributedString(string: "Buy me a coffee", attributes: attrs)
            var x: CGFloat = 12
            if let cup = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)) {
                let tinted = NSImage(size: cup.size, flipped: false) { r in
                    cup.draw(in: r)
                    NSColor.black.set()
                    r.fill(using: .sourceAtop)
                    return true
                }
                tinted.draw(in: NSRect(x: x, y: (rect.height - cup.size.height) / 2,
                                       width: cup.size.width, height: cup.size.height))
                x += cup.size.width + 8
            }
            str.draw(at: NSPoint(x: x, y: (rect.height - str.size().height) / 2))
            return true
        }
    }

    @MainActor
    static func show() {
        let text = "Vibe coded by lplaja using Claude\nFormulas with KaTeX (MIT license)\n\n\u{FFFC}"
        let credits = NSMutableAttributedString(string: text)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        credits.addAttributes([
            .paragraphStyle: para,
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.labelColor
        ], range: NSRange(location: 0, length: credits.length))
        // "Buy me a coffee" button drawn in code (no network); the \u{FFFC} character hosts it.
        let coffeeRange = (text as NSString).range(of: "\u{FFFC}")
        if coffeeRange.location != NSNotFound {
            let att = NSTextAttachment()
            att.attachmentCell = NSTextAttachmentCell(imageCell: coffeeButtonImage())
            let piece = NSMutableAttributedString(attachment: att)
            piece.addAttributes([.link: URL(string: "https://buymeacoffee.com/lplaja")!,
                                 .paragraphStyle: para],
                                range: NSRange(location: 0, length: piece.length))
            credits.replaceCharacters(in: coffeeRange, with: piece)
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "ClipEditor",
            .credits: credits
        ])
    }
}
