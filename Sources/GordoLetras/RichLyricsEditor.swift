import AppKit
import GordoCore
import SwiftUI

enum LyricFormatting {
    case bold, italic, underline, size(Int), family(String), color(Int), alignment(Int), clear
}

struct LyricFormatCommand: Identifiable {
    let id = UUID()
    let operation: LyricFormatting
}

/// NSTextView keeps one selection, pasteboard and undo manager for the song.
struct RichLyricsEditor: NSViewRepresentable {
    @Binding var lines: [SongLine]
    let command: LyricFormatCommand?
    let captureEnabled: Bool
    let capture: () -> Timecode?

    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator(editor: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        // TextKit 1 from the start: the timecode ruler reads the layout manager.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let text = Document(frame: .zero, textContainer: container)
        text.ownedStorage = storage
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.isRichText = true
        text.allowsUndo = true
        text.usesFindBar = true
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.importsGraphics = false
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = NSSize(width: 12, height: 9)
        text.delegate = context.coordinator
        scroll.documentView = text
        let ruler = TimecodeRuler(scrollView: scroll, orientation: .verticalRuler)
        ruler.clientView = text
        ruler.ruleThickness = RichLyricsEditor.rulerWidth
        // Since macOS 14 views draw outside their bounds unless told otherwise.
        if #available(macOS 14.0, *) { ruler.clipsToBounds = true }
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        context.coordinator.reload(text)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let text = scroll.documentView as? Document else { return }
        text.backgroundColor = DisplayAppearance.color(scheme == .dark ? 0x23262d : 0xffffff)
        if let ruler = scroll.verticalRulerView as? TimecodeRuler {
            ruler.dark = scheme == .dark
            ruler.needsDisplay = true
        }
        let coordinator = context.coordinator
        coordinator.editor = self
        if coordinator.lastLines != lines { coordinator.reload(text) }
        text.capture = captureEnabled ? { [weak coordinator, weak text] in
            guard let text else { return }
            coordinator?.stamp(text)
        } : nil
        if let command, coordinator.lastCommand != command.id {
            coordinator.lastCommand = command.id
            DispatchQueue.main.async { [weak coordinator, weak text] in
                guard let text else { return }
                coordinator?.format(command.operation, text: text)
            }
        }
    }

    static let rulerWidth: CGFloat = 104
    fileprivate static let source = NSAttributedString.Key("io.gordoletras.lyric-source")
    fileprivate static let attributes = NSAttributedString.Key("io.gordoletras.lyric-attributes")
    fileprivate static let blank = "\u{fffc}"
    fileprivate static let softBreak = "\u{2028}"

    final class Document: NSTextView {
        /// A view built on its own text stack does not keep the storage alive.
        var ownedStorage: NSTextStorage?
        var capture: (() -> Void)?
        var labels: [Int: String] = [:]

        override func keyDown(with event: NSEvent) {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if let capture, event.charactersIgnoringModifiers == " ", modifiers.isEmpty {
                capture()
            } else if event.charactersIgnoringModifiers == "\r", modifiers == .shift {
                insertText(RichLyricsEditor.softBreak, replacementRange: selectedRange())
            } else {
                super.keyDown(with: event)
            }
        }

        override func paste(_ sender: Any?) {
            let clipboard = NSPasteboard.general
            guard let data = clipboard.data(forType: .rtf),
                  data.count <= SongLibrary.maximumImportBytes,
                  let source = NSAttributedString(rtf: data, documentAttributes: nil),
                  let storage = textStorage else {
                super.pasteAsPlainText(sender)
                return
            }
            let range = selectedRange()
            guard shouldChangeText(in: range, replacementString: source.string) else { return }
            let pasted = NSMutableAttributedString(attributedString: source)
            let entire = NSRange(location: 0, length: source.length)
            source.enumerateAttributes(in: entire) { values, segment, _ in
                var converted = LyricAttributes()
                if let font = values[.font] as? NSFont {
                    converted.font = font.familyName
                    converted.size = min(200, max(8, Int(font.pointSize.rounded())))
                    let traits = NSFontManager.shared.traits(of: font)
                    converted.bold = traits.contains(.boldFontMask)
                    converted.italic = traits.contains(.italicFontMask)
                }
                if let color = (values[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB) {
                    converted.rgb = Int(color.redComponent * 255) << 16
                        | Int(color.greenComponent * 255) << 8 | Int(color.blueComponent * 255)
                }
                if let style = values[.underlineStyle] as? Int { converted.underline = style != 0 }
                if let paragraph = values[.paragraphStyle] as? NSParagraphStyle {
                    switch paragraph.alignment {
                    case .left: converted.alignment = 0
                    case .center: converted.alignment = 1
                    case .right: converted.alignment = 2
                    default: break
                    }
                }
                if let bytes = try? JSONEncoder().encode(converted) {
                    pasted.addAttribute(RichLyricsEditor.attributes, value: bytes, range: segment)
                }
            }
            // Keep the time association of the paragraph receiving the paste.
            if storage.length > 0, let id = storage.attribute(RichLyricsEditor.source,
                    at: min(range.location, storage.length - 1), effectiveRange: nil) {
                pasted.addAttribute(RichLyricsEditor.source, value: id, range: entire)
            }
            storage.replaceCharacters(in: range, with: pasted)
            setSelectedRange(NSRange(location: range.location + pasted.length, length: 0))
            didChangeText()
        }

    }

    final class TimecodeRuler: NSRulerView {
        var dark = false

        override func drawHashMarksAndLabels(in rect: NSRect) {
            let area = rect.intersection(bounds)
            DisplayAppearance.color(dark ? 0x2d313a : 0xe5e8ed).setFill()
            NSBezierPath(rect: area).fill()
            guard let text = clientView as? Document,
                  let manager = text.layoutManager, let container = text.textContainer else { return }
            let divider = DisplayAppearance.color(dark ? 0x414753 : 0xc5cbd4)
            divider.setFill()
            NSBezierPath(rect: CGRect(x: bounds.maxX - 1, y: area.minY, width: 1, height: area.height)).fill()
            let sourceText = text.string as NSString
            let origin = text.textContainerOrigin
            let visible = manager.glyphRange(forBoundingRect: text.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y),
                                             in: container)
            let style: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: DisplayAppearance.color(dark ? 0xc5cbd4 : 0x414753)
            ]
            let untimed: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.tertiaryLabelColor
            ]
            // As in publish(): only the first phrase that carries an identifier owns its time.
            // A phrase typed with Return inherits the attribute, never the timecode.
            var owners: [Int: Int] = [:]
            var claimed = Set<Int>()
            var start = 0
            for part in text.string.components(separatedBy: "\n") {
                if !part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, start < sourceText.length,
                   let id = text.textStorage?.attribute(RichLyricsEditor.source, at: start, effectiveRange: nil) as? Int,
                   claimed.insert(id).inserted {
                    owners[start] = id
                }
                start += part.utf16.count + 1
            }
            manager.enumerateLineFragments(forGlyphRange: visible) { _, used, _, glyphs, _ in
                let offset = manager.characterIndexForGlyph(at: glyphs.location)
                guard offset < sourceText.length,
                      offset == 0 || sourceText.character(at: offset - 1) == 10 else { return }
                // Empty rows are not phrases and get no marker.
                guard sourceText.character(at: offset) != 10 else { return }
                let label = owners[offset].flatMap { text.labels[$0] } ?? "Sin TC"
                let point = self.convert(NSPoint(x: origin.x, y: origin.y + used.minY), from: text)
                label.draw(at: NSPoint(x: 8, y: point.y + 2),
                           withAttributes: label == "Sin TC" ? untimed : style)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var editor: RichLyricsEditor
        var lastLines: [SongLine] = []
        var lastCommand: UUID?
        private var records: [Int: SongLine] = [:]
        private var updating = false

        init(editor: RichLyricsEditor) { self.editor = editor }

        func reload(_ text: Document) {
            updating = true
            let selection = text.selectedRange()
            let buffer = NSMutableAttributedString(string: "")
            let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.labelColor]
            records = Dictionary(uniqueKeysWithValues: editor.lines.enumerated().map { ($0.offset, $0.element) })
            text.labels = records.mapValues { $0.isTimed ? $0.time.description : "Sin TC" }
            for (index, line) in editor.lines.enumerated() {
                let content = line.isBlank && line.isTimed ? Self.blank : line.text.replacingOccurrences(of: "\n", with: Self.softBreak)
                let row = NSMutableAttributedString(string: content + "\n", attributes: base)
                row.addAttribute(Self.source, value: index, range: NSRange(location: 0, length: row.length))
                for run in line.localFormat ?? [] where run.isValid(in: line.text) {
                    apply(run.attributes, to: row, range: NSRange(location: run.location, length: run.length))
                }
                buffer.append(row)
            }
            text.textStorage?.setAttributedString(buffer)
            text.typingAttributes = base
            text.setSelectedRange(NSRange(location: min(selection.location, buffer.length), length: 0))
            lastLines = editor.lines
            updating = false
        }

        func textDidChange(_ notification: Notification) {
            guard !updating, let text = notification.object as? Document else { return }
            publish(text)
        }

        func stamp(_ text: Document) {
            guard let tc = editor.capture(), let storage = text.textStorage, storage.length > 0 else {
                NSSound.beep()
                return
            }
            let rows = rowRanges(storage.string)
            let cursor = text.selectedRange().location
            guard let index = rows.firstIndex(where: { NSLocationInRange(cursor, $0) || cursor == NSMaxRange($0) }),
                  !content(in: rows[index], storage: storage).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }
            let range = rows[index]
            let source = storage.attribute(Self.source, at: range.location, effectiveRange: nil) as? Int
            let identifier = (records.keys.max() ?? -1) + 1
            var line = source.flatMap { records[$0] } ?? SongLine(time: tc, text: "")
            line.time = tc
            line.pendingTiming = nil
            records[identifier] = line
            text.labels[identifier] = tc.description
            let length = min(storage.length - range.location, range.length + 1)
            storage.addAttribute(Self.source, value: identifier, range: NSRange(location: range.location, length: length))
            publish(text)
            if let next = rows.dropFirst(index + 1).first(where: {
                !content(in: $0, storage: storage).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) {
                text.setSelectedRange(NSRange(location: next.location, length: 0))
                text.scrollRangeToVisible(next)
            }
            text.needsDisplay = true
        }

        func format(_ operation: LyricFormatting, text: Document) {
            guard let storage = text.textStorage else { return }
            let range = text.selectedRange()
            guard range.length > 0, NSMaxRange(range) <= storage.length else { return }
            var runs: [(NSRange, LyricAttributes)] = []
            storage.enumerateAttribute(Self.attributes, in: range) { value, segment, _ in
                runs.append((segment, Self.decode(value)))
            }
            let previous = NSAttributedString(attributedString: storage)
            text.undoManager?.registerUndo(withTarget: self) { [weak text] coordinator in
                if let text { coordinator.restore(previous, in: text) }
            }
            storage.beginEditing()
            for (segment, existing) in runs {
                var changed = existing
                switch operation {
                case .bold: changed.bold = !(runs.first?.1.bold ?? false)
                case .italic: changed.italic = !(runs.first?.1.italic ?? false)
                case .underline: changed.underline = !(runs.first?.1.underline ?? false)
                case .size(let size): changed.size = size
                case .family(let name): changed.font = name
                case .color(let rgb): changed.rgb = rgb
                case .alignment(let alignment): changed.alignment = alignment
                case .clear: changed = LyricAttributes()
                }
                apply(changed, to: storage, range: segment)
            }
            storage.endEditing()
            publish(text)
        }

        private func restore(_ state: NSAttributedString, in text: Document) {
            guard let storage = text.textStorage else { return }
            let current = NSAttributedString(attributedString: storage)
            text.undoManager?.registerUndo(withTarget: self) { [weak text] coordinator in
                if let text { coordinator.restore(current, in: text) }
            }
            storage.setAttributedString(state)
            publish(text)
        }

        private func apply(_ local: LyricAttributes, to storage: NSMutableAttributedString, range: NSRange) {
            let fontSize = CGFloat(local.size ?? 16)
            var font = NSFont.systemFont(ofSize: fontSize, weight: local.bold == true ? .bold : .regular)
            if let name = local.font { font = NSFontManager.shared.convert(font, toFamily: name) }
            if local.italic == true { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            storage.addAttribute(.font, value: font, range: range)
            storage.addAttribute(.foregroundColor, value: local.rgb.map(DisplayAppearance.color) ?? NSColor.labelColor, range: range)
            storage.addAttribute(.underlineStyle, value: local.underline == true ? 1 : 0, range: range)
            let paragraph = NSMutableParagraphStyle()
            if let alignment = local.alignment {
                paragraph.alignment = alignment == 0 ? .left : alignment == 1 ? .center : .right
            }
            storage.addAttribute(.paragraphStyle, value: paragraph, range: range)
            if local == LyricAttributes() {
                storage.removeAttribute(Self.attributes, range: range)
            } else if let data = try? JSONEncoder().encode(local) {
                storage.addAttribute(Self.attributes, value: data, range: range)
            }
        }

        private func publish(_ text: Document) {
            text.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            guard let storage = text.textStorage else { return }
            var visited = Set<Int>()
            var result: [SongLine] = []
            for range in rowRanges(storage.string) {
                let value = content(in: range, storage: storage)
                guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let source = storage.attribute(Self.source, at: range.location, effectiveRange: nil) as? Int
                let existing = source.flatMap { visited.insert($0).inserted ? records[$0] : nil }
                if value == Self.blank {
                    if let existing, existing.isTimed, existing.isBlank { result.append(existing) }
                    continue
                }
                var line = existing ?? SongLine(time: Timecode(), text: "")
                line.text = value
                if existing == nil { line.pendingTiming = true }
                var runs: [LyricRun] = []
                storage.enumerateAttribute(Self.attributes, in: range) { raw, selected, _ in
                    guard raw != nil else { return }
                    let run = LyricRun(location: selected.location - range.location, length: selected.length,
                                       attributes: Self.decode(raw))
                    if run.isValid(in: value) { runs.append(run) }
                }
                line.localFormat = runs.isEmpty ? nil : runs
                result.append(line)
            }
            if result != lastLines {
                lastLines = result
                editor.lines = result
            }
        }

        private func rowRanges(_ string: String) -> [NSRange] {
            var start = 0
            return string.components(separatedBy: "\n").map { part in
                let range = NSRange(location: start, length: part.utf16.count)
                start += range.length + 1
                return range
            }
        }

        private func content(in range: NSRange, storage: NSAttributedString) -> String {
            (storage.string as NSString).substring(with: range).replacingOccurrences(of: Self.softBreak, with: "\n")
        }

        private static func decode(_ value: Any?) -> LyricAttributes {
            guard let bytes = value as? Data else { return LyricAttributes() }
            return (try? JSONDecoder().decode(LyricAttributes.self, from: bytes)) ?? LyricAttributes()
        }

        private static let source = RichLyricsEditor.source
        private static let attributes = RichLyricsEditor.attributes
        private static let blank = RichLyricsEditor.blank
        private static let softBreak = RichLyricsEditor.softBreak
    }
}
