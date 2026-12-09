import Foundation

/// Finding, inserting and changing links in markdown text.
enum MarkdownLinks {
    /// A link in the source text: `[text](url)`, or a bare web address.
    struct Link: Equatable, Sendable {
        /// Character range of the whole link in the source, brackets included.
        var range: Range<Int>
        var text: String
        var url: String
    }

    /// `[text](url)` or `[text](url "title")`. A leading `!` (an image) is captured to skip it.
    private static var inlinePattern: Regex<(Substring, Substring, Substring, Substring)> {
        /(!?)\[((?:\\.|[^\[\]\\])*)\]\(\s*<?([^\s)>]*)>?(?:\s+"[^"]*")?\s*\)/
    }
    /// A bare address, as the markdown renderer links it.
    private static var barePattern: Regex<Substring> {
        /https?:\/\/[^\s<>|()\[\]]+[^\s<>|()\[\].,;:!?'"]/
    }

    /// All links in the text, in order.
    static func links(in markdown: String) -> [Link] {
        var result: [Link] = []
        var covered: [Range<String.Index>] = []
        for match in markdown.matches(of: inlinePattern) {
            covered.append(match.range)
            guard match.output.1.isEmpty else { continue }
            result.append(Link(
                range: offsets(match.range, in: markdown),
                text: String(match.output.2),
                url: String(match.output.3)
            ))
        }
        for match in markdown.matches(of: barePattern) where !covered.contains(where: { $0.overlaps(match.range) }) {
            let url = String(markdown[match.range])
            result.append(Link(range: offsets(match.range, in: markdown), text: url, url: url))
        }
        return result.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The link that contains the character at `offset` (for example the first character
    /// of a link's text, as traced back from the formatted view).
    static func link(at offset: Int, in markdown: String) -> Link? {
        links(in: markdown).first { $0.range.contains(offset) }
    }

    /// Markdown for a link. Without text, the address is shown. Addresses without a scheme
    /// get `https://`, so "example.com" works as people expect.
    static func markdown(text: String, url: String) -> String {
        let address = normalizedURL(url)
        let label = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        return "[\(label.isEmpty ? address : label)](\(address))"
    }

    static func normalizedURL(_ url: String) -> String {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "%20")
        guard !trimmed.isEmpty else { return trimmed }
        if trimmed.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#, options: .regularExpression) != nil {
            return trimmed
        }
        return "https://" + trimmed
    }

    /// The link text without markdown escapes, for showing in the dialog.
    static func displayText(_ text: String) -> String {
        text.replacingOccurrences(of: #"\\(.)"#, with: "$1", options: .regularExpression)
    }

    /// Replaces the selection with a link and puts the cursor after it.
    static func insertLink(text: String, url: String, in source: String, selection: Range<Int>) -> TextEdit {
        var characters = Array(source)
        let lower = min(max(selection.lowerBound, 0), characters.count)
        let upper = min(max(selection.upperBound, lower), characters.count)
        let link = Array(markdown(text: text, url: url))
        characters.replaceSubrange(lower..<upper, with: link)
        let cursor = lower + link.count
        return TextEdit(text: String(characters), selection: cursor..<cursor)
    }

    /// Replaces a link with new text and address.
    static func replace(_ link: Link, text: String, url: String, in source: String) -> String {
        var characters = Array(source)
        guard link.range.upperBound <= characters.count else { return source }
        characters.replaceSubrange(link.range, with: Array(markdown(text: text, url: url)))
        return String(characters)
    }

    /// Replaces a link with its text, keeping the words but removing the link.
    static func remove(_ link: Link, in source: String) -> String {
        var characters = Array(source)
        guard link.range.upperBound <= characters.count else { return source }
        characters.replaceSubrange(link.range, with: Array(link.text))
        return String(characters)
    }

    private static func offsets(_ range: Range<String.Index>, in text: String) -> Range<Int> {
        let lower = text.distance(from: text.startIndex, to: range.lowerBound)
        return lower..<(lower + text[range].count)
    }
}
