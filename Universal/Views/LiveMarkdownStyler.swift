import UIKit

extension NSAttributedString.Key {
    /// Markdown symbols the editor hides, such as `**` or `# `. Laid out with no width.
    static let markdownHidden = NSAttributedString.Key("universal.markdownHidden")
    /// A list marker drawn as a symbol: a `MarkdownSymbol` raw value.
    static let markdownSymbol = NSAttributedString.Key("universal.markdownSymbol")
    /// A quote line, drawn with a bar at its leading edge.
    static let markdownQuote = NSAttributedString.Key("universal.markdownQuote")
}

/// What the editor draws in place of a list marker.
enum MarkdownSymbol: String {
    case bullet
    case task
    case doneTask

    /// The space the symbol takes before the text, matching the formatted view.
    var width: CGFloat {
        switch self {
        case .bullet: 26
        case .task, .doneTask: 34
        }
    }
}

/// Formats markdown text in a text storage the way the formatted view shows it, with the
/// symbols hidden. The text itself stays plain markdown.
@MainActor
enum LiveMarkdownStyler {
    static var bodyFont: UIFont { TextHitTester.font(.body) }
    private static let quoteIndent: CGFloat = 13

    static func headingFont(_ level: Int) -> UIFont {
        switch level {
        case 1: TextHitTester.font(.title1, bold: true)
        case 2: TextHitTester.font(.title2, bold: true)
        case 3: TextHitTester.font(.title3, bold: true)
        default: TextHitTester.font(.headline)
        }
    }

    static func apply(_ document: LiveMarkdown.Document, to storage: NSTextStorage, revealed: Int?) {
        let full = NSRange(location: 0, length: storage.length)
        guard full.length > 0 else { return }
        storage.beginEditing()
        defer { storage.endEditing() }

        storage.setAttributes(baseAttributes, range: full)

        for block in document.blocks where block.line.upperBound <= storage.length {
            style(block, in: storage, revealed: revealed)
        }
        for inline in document.inlines where inline.range.upperBound <= storage.length {
            style(inline, in: storage, revealed: revealed)
        }
    }

    static var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: bodyFont, .foregroundColor: UIColor.label, .paragraphStyle: NSParagraphStyle.default]
    }

    /// The attributes for typing at a position: the text's look without the hiding.
    static func typingAttributes(at location: Int, in storage: NSTextStorage) -> [NSAttributedString.Key: Any] {
        guard storage.length > 0 else { return baseAttributes }
        let index = max(0, min(location == 0 ? 0 : location - 1, storage.length - 1))
        var attributes = storage.attributes(at: index, effectiveRange: nil)
        attributes[.markdownHidden] = nil
        attributes[.markdownSymbol] = nil
        attributes[.backgroundColor] = nil
        if attributes[.foregroundColor] as? UIColor == .tertiaryLabel {
            attributes[.foregroundColor] = UIColor.label
        }
        return attributes
    }

    private static func style(_ block: LiveMarkdown.Block, in storage: NSTextStorage, revealed: Int?) {
        let line = block.line
        let paragraph = NSMutableParagraphStyle()
        switch block.kind {
        case .heading(let level):
            storage.addAttribute(.font, value: headingFont(level), range: line)
            paragraph.paragraphSpacingBefore = level <= 2 ? 6 : 2
        case .bullet, .task:
            let indent = (storage.attributedSubstring(from: NSRange(location: line.location, length: block.marker.location - line.location)).string as NSString)
                .size(withAttributes: [.font: bodyFont]).width
            let symbol: MarkdownSymbol = switch block.kind {
            case .task(done: true): .doneTask
            case .task: .task
            default: .bullet
            }
            paragraph.headIndent = indent + symbol.width
            if symbol == .doneTask {
                storage.addAttributes([
                    .foregroundColor: UIColor.secondaryLabel,
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .strikethroughColor: UIColor.secondaryLabel,
                ], range: block.content)
            }
            if block.marker.location != revealed {
                storage.addAttribute(.markdownSymbol, value: symbol.rawValue, range: NSRange(location: block.marker.location, length: 1))
            }
        case .numbered:
            storage.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: block.marker)
            let width = (storage.attributedSubstring(from: NSRange(location: line.location, length: block.marker.upperBound - line.location)).string as NSString)
                .size(withAttributes: [.font: bodyFont]).width
            paragraph.headIndent = width
        case .quote:
            paragraph.firstLineHeadIndent = quoteIndent
            paragraph.headIndent = quoteIndent
            storage.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: line)
            // On the text only: hidden symbols at the start of a line can sit in the line before.
            storage.addAttribute(.markdownQuote, value: true, range: block.content.length > 0 ? block.content : line)
        case .code, .codeFence, .table:
            storage.addAttribute(.font, value: TextHitTester.font(.callout, monospaced: true), range: line)
            if block.kind == .codeFence {
                storage.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: line)
            }
        case .paragraph, .blank:
            break
        }
        storage.addAttribute(.paragraphStyle, value: paragraph, range: line)

        guard block.hidesMarker else { return }
        if block.marker.location == revealed {
            storage.addAttribute(.foregroundColor, value: UIColor.tertiaryLabel, range: block.marker)
        } else {
            let hidden = storage.attribute(.markdownSymbol, at: block.marker.location, effectiveRange: nil) == nil
                ? block.marker
                : NSRange(location: block.marker.location + 1, length: block.marker.length - 1)
            storage.addAttribute(.markdownHidden, value: true, range: hidden)
        }
    }

    private static func style(_ inline: LiveMarkdown.Inline, in storage: NSTextStorage, revealed: Int?) {
        let content = inline.content
        switch inline.kind {
        case .bold: addTraits(.traitBold, in: content, storage: storage)
        case .italic: addTraits(.traitItalic, in: content, storage: storage)
        case .boldItalic: addTraits([.traitBold, .traitItalic], in: content, storage: storage)
        case .strikethrough:
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
        case .code:
            storage.enumerateAttribute(.font, in: content) { value, range, _ in
                let size = (value as? UIFont)?.pointSize ?? bodyFont.pointSize
                storage.addAttribute(.font, value: UIFont.monospacedSystemFont(ofSize: size * 0.94, weight: .regular), range: range)
            }
            storage.addAttribute(.backgroundColor, value: UIColor.tertiarySystemFill, range: content)
        case .link, .bareLink:
            storage.addAttribute(.foregroundColor, value: UIColor.tintColor, range: content)
        }

        guard inline.open.length > 0 else { return }
        if inline.range.location == revealed {
            storage.addAttribute(.foregroundColor, value: UIColor.tertiaryLabel, range: inline.open)
            storage.addAttribute(.foregroundColor, value: UIColor.tertiaryLabel, range: inline.close)
        } else {
            storage.addAttribute(.markdownHidden, value: true, range: inline.open)
            storage.addAttribute(.markdownHidden, value: true, range: inline.close)
        }
    }

    private static func addTraits(_ traits: UIFontDescriptor.SymbolicTraits, in range: NSRange, storage: NSTextStorage) {
        storage.enumerateAttribute(.font, in: range) { value, subrange, _ in
            let font = (value as? UIFont) ?? bodyFont
            let combined = font.fontDescriptor.symbolicTraits.union(traits)
            guard let descriptor = font.fontDescriptor.withSymbolicTraits(combined) else { return }
            storage.addAttribute(.font, value: UIFont(descriptor: descriptor, size: font.pointSize), range: subrange)
        }
    }
}

/// Lays out markdown with its symbols hidden and list markers drawn as bullets and
/// checkboxes, using the attributes `LiveMarkdownStyler` sets.
final class MarkdownLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        delegate = self
    }

    private func symbol(at characterIndex: Int) -> MarkdownSymbol? {
        guard let storage = textStorage, characterIndex < storage.length,
              let raw = storage.attribute(.markdownSymbol, at: characterIndex, effectiveRange: nil) as? String
        else { return nil }
        return MarkdownSymbol(rawValue: raw)
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>,
        font: UIFont,
        forGlyphRange glyphRange: NSRange
    ) -> Int {
        guard let storage = textStorage else { return 0 }
        var changed = false
        var newProperties = [NSLayoutManager.GlyphProperty](repeating: [], count: glyphRange.length)
        for i in 0..<glyphRange.length {
            let index = characterIndexes[i]
            newProperties[i] = properties[i]
            guard index < storage.length else { continue }
            let attributes = storage.attributes(at: index, effectiveRange: nil)
            if attributes[.markdownSymbol] != nil {
                newProperties[i] = .controlCharacter
                changed = true
            } else if attributes[.markdownHidden] != nil {
                newProperties[i] = .null
                changed = true
            }
        }
        guard changed else { return 0 }
        newProperties.withUnsafeBufferPointer { buffer in
            setGlyphs(glyphs, properties: buffer.baseAddress!, characterIndexes: characterIndexes, font: font, forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldUse action: NSLayoutManager.ControlCharacterAction,
        forControlCharacterAt characterIndex: Int
    ) -> NSLayoutManager.ControlCharacterAction {
        symbol(at: characterIndex) != nil ? .whitespace : action
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        boundingBoxForControlGlyphAt glyphIndex: Int,
        for textContainer: NSTextContainer,
        proposedLineFragment proposedRect: CGRect,
        glyphPosition: CGPoint,
        characterIndex: Int
    ) -> CGRect {
        let width = symbol(at: characterIndex)?.width ?? 0
        return CGRect(x: glyphPosition.x, y: glyphPosition.y, width: width, height: proposedRect.height)
    }

    /// Where the symbol for the list marker at a character is drawn, in text container coordinates.
    func symbolRect(at characterIndex: Int) -> CGRect? {
        guard let symbol = symbol(at: characterIndex) else { return nil }
        let glyph = glyphIndexForCharacter(at: characterIndex)
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let position = location(forGlyphAt: glyph)
        return CGRect(x: line.minX + position.x, y: line.minY, width: symbol.width, height: line.height)
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.markdownQuote, in: characters) { value, range, _ in
            guard value != nil else { return }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in
                let bar = CGRect(x: origin.x + rect.minX, y: origin.y + rect.minY, width: 3, height: rect.height)
                UIColor.tintColor.setFill()
                UIBezierPath(roundedRect: bar, cornerRadius: 1.5).fill()
            }
        }
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.markdownSymbol, in: characters) { value, range, _ in
            guard let raw = value as? String, let symbol = MarkdownSymbol(rawValue: raw),
                  let box = symbolRect(at: range.location)
            else { return }
            let glyph = glyphIndexForCharacter(at: range.location)
            let baseline = origin.y + lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + location(forGlyphAt: glyph).y
            let font = TextHitTester.font(.body)
            switch symbol {
            case .bullet:
                let bullet = NSAttributedString(string: "•", attributes: [.font: font, .foregroundColor: UIColor.secondaryLabel])
                let size = bullet.size()
                // Right-aligned in an 18 pt column, 8 pt before the text, as in the formatted view.
                bullet.draw(at: CGPoint(x: origin.x + box.minX + 18 - size.width, y: baseline - font.ascender))
            case .task, .doneTask:
                let configuration = UIImage.SymbolConfiguration(font: TextHitTester.font(.title3))
                let name = symbol == .doneTask ? "checkmark.circle.fill" : "circle"
                let color: UIColor = symbol == .doneTask ? .tintColor : .secondaryLabel
                guard let image = UIImage(systemName: name, withConfiguration: configuration)?
                    .withTintColor(color, renderingMode: .alwaysOriginal)
                else { return }
                let size = image.size
                let center = baseline - font.capHeight / 2
                image.draw(in: CGRect(x: origin.x + box.minX + (24 - size.width) / 2, y: center - size.height / 2, width: size.width, height: size.height))
            }
        }
    }
}
