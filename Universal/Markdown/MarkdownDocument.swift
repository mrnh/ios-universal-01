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
        case table(Table)
    }

    /// A GitHub-style table: a header row, a delimiter row (`| --- | :-: |`) and body rows.
    struct Table: Equatable, Sendable {
        enum Alignment: Equatable, Sendable {
            case leading, center, trailing
        }

        struct Cell: Equatable, Sendable {
            var text: String
            /// Where `text` sits in the source. Not part of equality.
            var source = TextSource()

            static func == (lhs: Self, rhs: Self) -> Bool { lhs.text == rhs.text }
        }

        var alignments: [Alignment]
        var header: [Cell]
        /// Body rows, each with exactly as many cells as the header.
        var rows: [[Cell]]
        /// Source line of the header row, counted from 0. Identifies the table for edits.
        var line: Int = 0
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
        /// Where `text` sits in the source. Not part of equality.
        var source = TextSource()

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.marker == rhs.marker && lhs.level == rhs.level && lhs.text == rhs.text && lhs.line == rhs.line
        }
    }

    /// Where each line of a block's text starts in the source, so that a position in the
    /// rendered text can be traced back to the markdown (to put the cursor where the user tapped).
    struct TextSource: Equatable, Sendable {
        struct LineStart: Equatable, Sendable {
            /// Source line, counted from 0.
            var line: Int
            /// Character offset in that source line where the block text's line begins.
            var column: Int
        }

        /// One entry per line of the block's text (lines are separated by "\n").
        var lineStarts: [LineStart] = []
    }

    let blocks: [Block]
    /// The source of each block's text, parallel to `blocks`. Lists keep theirs per item,
    /// thematic breaks have none.
    let sources: [TextSource?]

    init(blocks: [Block]) {
        self.blocks = blocks
        self.sources = Array(repeating: nil, count: blocks.count)
    }

    init(parsing markdown: String) {
        var parser = Parser(markdown: markdown)
        self.blocks = parser.parse()
        self.sources = parser.sources
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.blocks == rhs.blocks
    }
}

// MARK: - Parser

private struct Parser {
    private let lines: [Substring]
    private var index = 0
    private var blocks: [MarkdownDocument.Block] = []
    private(set) var sources: [MarkdownDocument.TextSource?] = []

    private typealias LineStart = MarkdownDocument.TextSource.LineStart

    private mutating func append(_ block: MarkdownDocument.Block, _ starts: [LineStart]?) {
        blocks.append(block)
        sources.append(starts.map { MarkdownDocument.TextSource(lineStarts: $0) })
    }

    private static func leadingWhitespace(_ line: Substring) -> Int {
        line.prefix { $0 == " " || $0 == "\t" }.count
    }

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
                append(heading, [LineStart(line: index, column: Self.headingTextColumn(in: line))])
                index += 1
            } else if Self.isThematicBreak(trimmed) {
                append(.thematicBreak, nil)
                index += 1
            } else if trimmed.hasPrefix(">") {
                parseQuote()
            } else if isTableStart(at: index) {
                parseTable()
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
        var starts: [LineStart] = []
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(fence), trimmed.allSatisfy({ $0 == fence.first }) {
                index += 1
                break
            }
            code.append(lines[index])
            starts.append(LineStart(line: index, column: 0))
            index += 1
        }
        append(.code(language: language, text: code.joined(separator: "\n")), starts.isEmpty ? nil : starts)
    }

    private mutating func parseQuote() {
        var quoted: [String] = []
        var starts: [LineStart] = []
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(">") else { break }
            var content = trimmed.dropFirst()
            var column = Self.leadingWhitespace(lines[index]) + 1
            if content.first == " " {
                content = content.dropFirst()
                column += 1
            }
            quoted.append(String(content))
            starts.append(LineStart(line: index, column: column))
            index += 1
        }
        append(.quote(quoted.joined(separator: "\n")), starts)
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
            let line = lines[index]
            // The item text is the end of the line, minus trailing spaces.
            let trimmedEnd = line.count - (line.reversed().prefix { $0 == " " || $0 == "\t" }.count)
            item.source = .init(lineStarts: [LineStart(line: index, column: max(trimmedEnd - item.text.count, 0))])
            items.append(item)
            index += 1
        }
        append(.list(items), nil)
    }

    private mutating func parseParagraph() {
        var text: [String] = []
        var starts: [LineStart] = []
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty
                || Self.codeFence(in: trimmed) != nil
                || Self.heading(in: trimmed) != nil
                || Self.isThematicBreak(trimmed)
                || trimmed.hasPrefix(">")
                || isTableStart(at: index)
                || Self.listItem(in: line) != nil {
                break
            }
            text.append(trimmed)
            starts.append(LineStart(line: index, column: Self.leadingWhitespace(line)))
            index += 1
        }
        append(.paragraph(text.joined(separator: "\n")), starts)
    }

    // MARK: Tables

    /// A table starts with a row containing a pipe, followed by a delimiter row
    /// with the same number of cells.
    private func isTableStart(at index: Int) -> Bool {
        guard index + 1 < lines.count, lines[index].contains("|") else { return false }
        let header = MarkdownTableSyntax.cells(in: lines[index])
        guard let alignments = MarkdownTableSyntax.alignments(in: lines[index + 1]) else { return false }
        return header.count == alignments.count
    }

    private mutating func parseTable() {
        let line = index
        let alignments = MarkdownTableSyntax.alignments(in: lines[index + 1]) ?? []
        let header = cells(at: index, count: alignments.count)
        index += 2

        var rows: [[MarkdownDocument.Table.Cell]] = []
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, trimmed.contains("|") else { break }
            rows.append(cells(at: index, count: alignments.count))
            index += 1
        }
        append(.table(.init(alignments: alignments, header: header, rows: rows, line: line)), nil)
    }

    /// The cells of a row, padded or cut to `count`.
    private func cells(at lineIndex: Int, count: Int) -> [MarkdownDocument.Table.Cell] {
        let line = lines[lineIndex]
        var result = MarkdownTableSyntax.cells(in: line).prefix(count).map { cell in
            MarkdownDocument.Table.Cell(
                text: cell.text,
                source: .init(lineStarts: [LineStart(line: lineIndex, column: cell.column)])
            )
        }
        while result.count < count {
            // Missing cells are empty; a tap on one edits the end of the row.
            result.append(.init(text: "", source: .init(lineStarts: [LineStart(line: lineIndex, column: line.count)])))
        }
        return Array(result)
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

    /// Character offset where a heading's text starts: after the hashes and spaces.
    private static func headingTextColumn(in line: Substring) -> Int {
        let afterIndent = line.dropFirst(leadingWhitespace(line))
        let afterHashes = afterIndent.drop { $0 == "#" }
        let afterSpaces = afterHashes.drop { $0 == " " || $0 == "\t" }
        return line.count - afterSpaces.count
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
