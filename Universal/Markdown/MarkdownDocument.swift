import Foundation

/// A markdown text split into blocks (headings, lists, quotes, code, paragraphs).
///
/// SwiftUI's `Text` renders inline markdown (bold, italic, code, links, strikethrough)
/// but not block elements. This type covers the block level. Inline formatting inside
/// each block is left as markdown and rendered by `MarkdownInline`.
///
/// Supported block syntax: ATX headings (`#` to `######`), paragraphs, bullet lists
/// (`-`, `*`, `+`), numbered lists (`1.` or `1)`), task lists (`- [ ]`, `- [x]`),
/// block quotes (`>`), fenced code blocks (```` ``` ```` or `~~~`) and
/// thematic breaks (`---`, `***`, `___`). Line breaks inside a paragraph are kept,
/// because that is what people expect from a notes app.
struct MarkdownDocument: Equatable, Sendable {
    enum Block: Equatable, Sendable {
        case heading(level: Int, text: String)
        case paragraph(String)
        case list([ListItem])
        case quote(String)
        case code(language: String?, text: String)
        case thematicBreak
    }

    struct ListItem: Equatable, Sendable {
        enum Marker: Equatable, Sendable {
            case bullet
            case number(Int)
            case task(isDone: Bool)
        }

        var marker: Marker
        /// Nesting depth, starting at 0.
        var level: Int
        var text: String
        /// Index of the source line, counted from 0. Used to check off tasks in the text.
        var line: Int = 0
    }

    let blocks: [Block]

    init(blocks: [Block]) {
        self.blocks = blocks
    }

    init(parsing markdown: String) {
        var parser = Parser(markdown: markdown)
        self.blocks = parser.parse()
    }
}

// MARK: - Parser

private struct Parser {
    private let lines: [Substring]
    private var index = 0
    private var blocks: [MarkdownDocument.Block] = []

    init(markdown: String) {
        lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
    }

    mutating func parse() -> [MarkdownDocument.Block] {
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
            } else if let fence = Self.codeFence(in: trimmed) {
                parseCodeBlock(fence: fence)
            } else if let heading = Self.heading(in: trimmed) {
                blocks.append(heading)
                index += 1
            } else if Self.isThematicBreak(trimmed) {
                blocks.append(.thematicBreak)
                index += 1
            } else if trimmed.hasPrefix(">") {
                parseQuote()
            } else if Self.listItem(in: line) != nil {
                parseList()
            } else {
                parseParagraph()
            }
        }
        return blocks
    }

    // MARK: Blocks spanning several lines

    private mutating func parseCodeBlock(fence: String) {
        let opening = lines[index].trimmingCharacters(in: .whitespaces)
        let info = opening.dropFirst(fence.count).trimmingCharacters(in: .whitespaces)
        let language = info.split(separator: " ").first.map(String.init)
        index += 1

        var code: [Substring] = []
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(fence), trimmed.allSatisfy({ $0 == fence.first }) {
                index += 1
                break
            }
            code.append(lines[index])
            index += 1
        }
        blocks.append(.code(language: language, text: code.joined(separator: "\n")))
    }

    private mutating func parseQuote() {
        var quoted: [String] = []
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(">") else { break }
            var content = trimmed.dropFirst()
            if content.first == " " { content = content.dropFirst() }
            quoted.append(String(content))
            index += 1
        }
        blocks.append(.quote(quoted.joined(separator: "\n")))
    }

    private mutating func parseList() {
        var items: [MarkdownDocument.ListItem] = []
        var indents: [Int] = []

        while index < lines.count, let (indent, item) = Self.listItem(in: lines[index]) {
            // Every deeper indent opens a new level; going back closes levels.
            while let last = indents.last, indent < last { indents.removeLast() }
            if indents.last != indent { indents.append(indent) }

            var item = item
            item.level = indents.count - 1
            item.line = index
            items.append(item)
            index += 1
        }
        blocks.append(.list(items))
    }

    private mutating func parseParagraph() {
        var text: [String] = []
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty
                || Self.codeFence(in: trimmed) != nil
                || Self.heading(in: trimmed) != nil
                || Self.isThematicBreak(trimmed)
                || trimmed.hasPrefix(">")
                || Self.listItem(in: line) != nil {
                break
            }
            text.append(trimmed)
            index += 1
        }
        blocks.append(.paragraph(text.joined(separator: "\n")))
    }

    // MARK: Single-line recognizers

    private static func codeFence(in trimmed: String) -> String? {
        for character in ["`", "~"] {
            let fence = String(repeating: character, count: 3)
            if trimmed.hasPrefix(fence) {
                return String(trimmed.prefix { String($0) == character })
            }
        }
        return nil
    }

    private static func heading(in trimmed: String) -> MarkdownDocument.Block? {
        let hashes = trimmed.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.isEmpty || rest.first == " " else { return nil }

        var text = rest.trimmingCharacters(in: .whitespaces)
        // Optional closing hashes, as in "## Title ##".
        if text.hasSuffix("#") {
            let withoutClosing = text.replacingOccurrences(of: "#+$", with: "", options: .regularExpression)
            if withoutClosing.isEmpty || withoutClosing.hasSuffix(" ") {
                text = withoutClosing.trimmingCharacters(in: .whitespaces)
            }
        }
        return .heading(level: hashes, text: text)
    }

    private static func isThematicBreak(_ trimmed: String) -> Bool {
        let characters = trimmed.filter { $0 != " " }
        guard characters.count >= 3, let first = characters.first, "-*_".contains(first) else {
            return false
        }
        return characters.allSatisfy { $0 == first }
    }

    /// Recognizes a list item and returns its indentation (in spaces) and content.
    private static func listItem(in line: Substring) -> (Int, MarkdownDocument.ListItem)? {
        var indent = 0
        for character in line {
            if character == " " { indent += 1 } else if character == "\t" { indent += 4 } else { break }
        }
        let content = line.drop { $0 == " " || $0 == "\t" }

        if let first = content.first, "-*+".contains(first), content.dropFirst().first == " " {
            let text = content.dropFirst(2).trimmingCharacters(in: .whitespaces)
            if let task = taskItem(in: text) {
                return (indent, task)
            }
            return (indent, .init(marker: .bullet, level: 0, text: text))
        }

        let digits = content.prefix { $0.isASCII && $0.isNumber }
        if (1...9).contains(digits.count), let number = Int(digits) {
            let rest = content.dropFirst(digits.count)
            if let delimiter = rest.first, delimiter == "." || delimiter == ")",
               rest.dropFirst().first == " " {
                let text = rest.dropFirst(2).trimmingCharacters(in: .whitespaces)
                return (indent, .init(marker: .number(number), level: 0, text: text))
            }
        }
        return nil
    }

    private static func taskItem(in text: String) -> MarkdownDocument.ListItem? {
        let lowercased = text.lowercased()
        for (prefix, isDone) in [("[ ]", false), ("[x]", true)] where lowercased.hasPrefix(prefix) {
            let rest = text.dropFirst(prefix.count)
            guard rest.isEmpty || rest.first == " " else { return nil }
            return .init(marker: .task(isDone: isDone), level: 0, text: rest.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}
