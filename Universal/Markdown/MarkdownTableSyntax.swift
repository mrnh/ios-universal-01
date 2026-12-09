import Foundation

/// Reading and writing the rows of a markdown table.
enum MarkdownTableSyntax {
    struct RawCell: Equatable {
        /// The cell text without surrounding spaces.
        var text: String
        /// Character offset in the line where the text starts. For an empty cell,
        /// a spot inside the cell where typing puts text into it.
        var column: Int
    }

    /// Splits a row at unescaped pipes. A leading and a trailing pipe are optional.
    static func cells(in line: some StringProtocol) -> [RawCell] {
        let characters = Array(line)
        var boundaries: [Int] = []
        var escaped = false
        for (index, character) in characters.enumerated() {
            if character == "|", !escaped { boundaries.append(index) }
            escaped = character == "\\" && !escaped
        }

        // Cell ranges between the pipes, dropping the empty parts outside the outer pipes.
        var ranges: [Range<Int>] = []
        var start = 0
        for boundary in boundaries {
            ranges.append(start..<boundary)
            start = boundary + 1
        }
        ranges.append(start..<characters.count)
        if let first = ranges.first, isBlank(characters[first]), boundaries.first.map({ isBlank(characters[0..<$0]) }) == true {
            ranges.removeFirst()
        }
        if let last = ranges.last, isBlank(characters[last]), ranges.count > 1 || !boundaries.isEmpty {
            ranges.removeLast()
        }

        return ranges.map { range in
            let content = characters[range]
            let leading = content.prefix { $0 == " " || $0 == "\t" }.count
            let text = String(content).trimmingCharacters(in: .whitespaces)
            let column = text.isEmpty ? range.lowerBound + min(1, range.count) : range.lowerBound + leading
            return RawCell(text: text, column: column)
        }
    }

    /// The column alignments if the line is a delimiter row such as `| --- | :-: | --: |`.
    static func alignments(in line: some StringProtocol) -> [MarkdownDocument.Table.Alignment]? {
        guard line.contains("-") else { return nil }
        let cells = cells(in: line)
        guard !cells.isEmpty else { return nil }
        var result: [MarkdownDocument.Table.Alignment] = []
        for cell in cells {
            let text = cell.text.replacingOccurrences(of: " ", with: "")
            let dashes = text.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            guard !dashes.isEmpty, dashes.allSatisfy({ $0 == "-" }) else { return nil }
            switch (text.hasPrefix(":"), text.hasSuffix(":")) {
            case (true, true): result.append(.center)
            case (false, true): result.append(.trailing)
            default: result.append(.leading)
            }
        }
        // A single dash run without any pipe is a thematic break or setext line, not a table.
        guard line.contains("|") else { return nil }
        return result
    }

    /// A row as markdown: `| a | b |`.
    static func row(_ cells: [String]) -> String {
        "| " + cells.joined(separator: " | ") + " |"
    }

    /// The delimiter row for the given alignments.
    static func delimiterRow(_ alignments: [MarkdownDocument.Table.Alignment]) -> String {
        row(alignments.map { alignment in
            switch alignment {
            case .leading: "---"
            case .center: ":-:"
            case .trailing: "--:"
            }
        })
    }

    private static func isBlank(_ characters: ArraySlice<Character>) -> Bool {
        characters.allSatisfy { $0 == " " || $0 == "\t" }
    }
}
