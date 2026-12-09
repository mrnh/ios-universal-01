import SwiftUI
import UIKit

/// Finds the character under a point in text that SwiftUI rendered, by laying out the same
/// text with the same fonts in TextKit. SwiftUI's `Text` offers no way to ask this itself.
enum TextHitTester {
    struct Hit: Equatable {
        /// Where a cursor goes for the point: before or after the character under it,
        /// whichever side is nearer. 0 through the text length.
        var insertionIndex: Int
        /// The character under the point, if the point is on one.
        var characterIndex: Int?
    }

    /// - Parameters:
    ///   - point: In the coordinate space of the rendered text, origin at its top leading corner.
    ///   - width: The width the text was laid out in. `nil` for text that does not wrap.
    @MainActor
    static func hit(at point: CGPoint, in text: AttributedString, font: UIFont, width: CGFloat?) -> Hit {
        let string = String(text.characters)
        guard !string.isEmpty else { return Hit(insertionIndex: 0, characterIndex: nil) }

        let storage = NSTextStorage(attributedString: attributed(text, baseFont: font))
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)

        var fraction: CGFloat = 0
        let glyph = layout.glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: &fraction)
        let utf16Index = layout.characterIndexForGlyph(at: glyph)
        let nsString = storage.string as NSString
        let lineRect = layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)

        let isLineBreak = utf16Index < nsString.length && nsString.character(at: utf16Index) == 0x0A
        var insertion = utf16Index
        if !isLineBreak, fraction > 0.5 {
            insertion = NSMaxRange(nsString.rangeOfComposedCharacterSequence(at: utf16Index))
        }
        let isOnCharacter = !isLineBreak && lineRect.insetBy(dx: 0, dy: -2).contains(point)
            && point.x <= lineRect.maxX

        return Hit(
            insertionIndex: characterOffset(ofUTF16: insertion, in: string),
            characterIndex: isOnCharacter ? characterOffset(ofUTF16: utf16Index, in: string) : nil
        )
    }

    /// The width the text takes on one line (or its longest line), rounded up.
    @MainActor
    static func idealWidth(of text: AttributedString, font: UIFont) -> CGFloat {
        let bounds = attributed(text, baseFont: font).boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(bounds.width)
    }

    /// The text with the fonts SwiftUI uses for its inline markdown styles.
    private static func attributed(_ text: AttributedString, baseFont: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for run in text.runs {
            let intent = run.inlinePresentationIntent ?? []
            var font = baseFont
            if intent.contains(.code) {
                font = .monospacedSystemFont(ofSize: baseFont.pointSize, weight: intent.contains(.stronglyEmphasized) ? .bold : .regular)
            } else {
                var traits = baseFont.fontDescriptor.symbolicTraits
                if intent.contains(.stronglyEmphasized) { traits.insert(.traitBold) }
                if intent.contains(.emphasized) { traits.insert(.traitItalic) }
                if let descriptor = baseFont.fontDescriptor.withSymbolicTraits(traits) {
                    font = UIFont(descriptor: descriptor, size: baseFont.pointSize)
                }
            }
            result.append(NSAttributedString(string: String(text[run.range].characters), attributes: [.font: font]))
        }
        return result
    }

    private static func characterOffset(ofUTF16 offset: Int, in string: String) -> Int {
        let utf16 = string.utf16
        let index = utf16.index(utf16.startIndex, offsetBy: min(max(offset, 0), utf16.count))
        return string.distance(from: string.startIndex, to: String.Index(index, within: string) ?? string.endIndex)
    }

    /// The UIKit font matching a SwiftUI text style, with optional bold weight.
    static func font(_ style: UIFont.TextStyle, bold: Bool = false, monospaced: Bool = false) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        if monospaced {
            return .monospacedSystemFont(ofSize: base.pointSize, weight: bold ? .bold : .regular)
        }
        guard bold, let descriptor = base.fontDescriptor.withSymbolicTraits(.traitBold) else { return base }
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
}

/// Text that reports where it was tapped: links open, and any other tap gives the
/// insertion index in the rendered text.
struct TappableText: View {
    let text: AttributedString
    let uiFont: UIFont
    /// Whether the text wraps to the available width (`false` for code).
    var wraps = true
    /// Called with the rendered index of a link's first character when the user chooses
    /// "Edit URL" after long-pressing text with links.
    var onEditLink: ((Int) -> Void)? = nil
    let onTap: (Int) -> Void

    @Environment(\.openURL) private var openURL
    @State private var width: CGFloat = 0

    var body: some View {
        let links = TappableText.links(in: text)
        if let onEditLink, !links.isEmpty {
            tappable.contextMenu {
                TappableText.editLinkButtons(links, action: onEditLink)
            }
        } else {
            tappable
        }
    }

    /// Links in rendered text: where each starts, its text and its address.
    struct RenderedLink {
        var start: Int
        var text: String
        var url: URL
    }

    static func links(in text: AttributedString) -> [RenderedLink] {
        var result: [RenderedLink] = []
        var offset = 0
        for run in text.runs {
            let length = text[run.range].characters.count
            if let url = run.link {
                // Neighbouring runs of one link (for example a bold word in it) belong together.
                if let last = result.last, last.url == url, last.start + last.text.count == offset {
                    result[result.count - 1].text += String(text[run.range].characters)
                } else {
                    result.append(RenderedLink(start: offset, text: String(text[run.range].characters), url: url))
                }
            }
            offset += length
        }
        return result
    }

    /// "Edit URL" for a single link; with several, one button per link, named by its text.
    @ViewBuilder
    static func editLinkButtons(_ links: [RenderedLink], action: @escaping (Int) -> Void) -> some View {
        if links.count == 1, let link = links.first {
            Button("Edit URL", systemImage: "link") { action(link.start) }
        } else {
            ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                Button("Edit URL: \(link.text)", systemImage: "link") { action(link.start) }
            }
        }
    }

    private var tappable: some View {
        Text(text)
            .frame(maxWidth: wraps ? .infinity : nil, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .local) { point in
                let hit = TextHitTester.hit(at: point, in: text, font: uiFont, width: wraps ? width : nil)
                if let index = hit.characterIndex, let url = link(at: index) {
                    openURL(url)
                } else {
                    onTap(hit.insertionIndex)
                }
            }
    }

    private func link(at index: Int) -> URL? {
        guard index < text.characters.count else { return nil }
        let position = text.index(text.startIndex, offsetByCharacters: index)
        return text[position...].runs.first?.link
    }
}
