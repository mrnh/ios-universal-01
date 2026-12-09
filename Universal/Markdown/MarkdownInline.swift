import Foundation

/// Inline markdown (bold, italic, code, links, strikethrough) inside a single block.
enum MarkdownInline {
    /// Parses inline markdown. Falls back to the plain text if parsing fails.
    /// - Parameter sourcePositions: Marks each run with where it came from in `markdown`,
    ///   which `MarkdownSourceMap` uses to trace taps back to the text.
    static func attributedString(from markdown: String, sourcePositions: Bool = false) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible,
            appliesSourcePositionAttributes: sourcePositions
        )
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }

    /// The text without any inline markdown syntax.
    static func plainText(from markdown: String) -> String {
        String(attributedString(from: markdown).characters)
    }
}

extension MarkdownDocument {
    /// The text of the whole document without markdown syntax, on a single line,
    /// shortened to `maxLength` characters. Used for the preview in the note list.
    static func previewText(for markdown: String, maxLength: Int = 200) -> String {
        var parts: [String] = []
        var length = 0
        for block in MarkdownDocument(parsing: markdown).blocks {
            let text: String
            switch block {
            case .heading(_, let value), .paragraph(let value), .quote(let value):
                text = MarkdownInline.plainText(from: value)
            case .list(let items):
                text = items.map { MarkdownInline.plainText(from: $0.text) }.joined(separator: " ")
            case .code(_, let value):
                text = value
            case .table(let table):
                text = ([table.header] + table.rows)
                    .flatMap { $0.map { MarkdownInline.plainText(from: $0.text) } }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
            case .thematicBreak:
                continue
            }
            let singleLine = text
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !singleLine.isEmpty else { continue }
            parts.append(singleLine)
            length += singleLine.count + 1
            if length > maxLength { break }
        }
        let joined = parts.joined(separator: " ")
        guard joined.count > maxLength else { return joined }
        return String(joined.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
