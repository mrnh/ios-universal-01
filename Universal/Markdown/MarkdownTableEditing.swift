import Foundation

/// Changes to markdown tables. Pure functions on the note text, like `MarkdownEditing`.
enum MarkdownTableEditing {
    enum Action: Equatable, Sendable {
        case addRow
        case addColumn
        /// Row 0 is the header row; body rows follow from 1.
        case deleteRow(Int)
        case deleteColumn(Int)
    }

    /// Inserts an empty table with two columns (a header row and one body row) on the
    /// cursor's line if that line is empty, or else on a new line below it. The cursor
    /// goes into the first cell.
    static func insertTable(in text: String, selection: Range<Int>) -> TextEdit {
        let table = [
            MarkdownTableSyntax.row(["", ""]),
            MarkdownTableSyntax.delimiterRow([.leading, .leading]),
            MarkdownTableSyntax.row(["", ""]),
        ].joined(separator: "\n")

        let characters = Array(text)
        let cursor = min(max(selection.lowerBound, 0), characters.count)
        var lineStart = cursor
        while lineStart > 0, characters[lineStart - 1] != "\n" { lineStart -= 1 }
        var lineEnd = cursor
        while lineEnd < characters.count, characters[lineEnd] != "\n" { lineEnd += 1 }

        let line = characters[lineStart..<lineEnd]
        let isBlank = line.allSatisfy { $0 == " " || $0 == "\t" }
        let tableStart: Int
        var result: [Character]
        if isBlank {
            result = Array(characters[..<lineStart]) + Array(table)
            tableStart = lineStart
        } else {
            result = Array(characters[..<lineEnd]) + ["\n"] + Array(table)
            tableStart = lineEnd + 1
        }
        let rest = Array(characters[lineEnd...])
        // Keep following text out of the table with a blank line.
        if let next = rest.dropFirst().split(separator: "\n", omittingEmptySubsequences: false).first,
           rest.first == "\n", !next.allSatisfy({ $0 == " " || $0 == "\t" }) {
            result += ["\n"]
        }
        result += rest

        let firstCell = tableStart + 2
        return TextEdit(text: String(result), selection: firstCell..<firstCell)
    }

    /// Applies an action to the table whose header row is on source line `tableLine`.
    static func apply(_ action: Action, toTableAt tableLine: Int, in text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard tableLine >= 0, tableLine + 1 < lines.count,
              let alignments = MarkdownTableSyntax.alignments(in: lines[tableLine + 1])
        else { return text }

        // The table's rows: header, delimiter, body rows up to the first line that is not a row.
        var end = tableLine + 2
        while end < lines.count {
            let trimmed = lines[end].trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, trimmed.contains("|") else { break }
            end += 1
        }
        let columns = alignments.count
        var header = cellTexts(lines[tableLine], count: columns)
        var body = lines[(tableLine + 2)..<end].map { cellTexts($0, count: columns) }
        var aligns = alignments

        switch action {
        case .addRow:
            body.append(Array(repeating: "", count: columns))
        case .addColumn:
            header.append("")
            aligns.append(.leading)
            body = body.map { $0 + [""] }
        case .deleteRow(let row):
            if row == 0 {
                guard !body.isEmpty else { return removing(tableLine..<end, from: lines) }
                header = body.removeFirst()
            } else if body.indices.contains(row - 1) {
                body.remove(at: row - 1)
            }
        case .deleteColumn(let column):
            guard columns > 1 else { return removing(tableLine..<end, from: lines) }
            guard column >= 0, column < columns else { return text }
            header.remove(at: column)
            aligns.remove(at: column)
            body = body.map { var row = $0; row.remove(at: column); return row }
        }

        let rebuilt = [MarkdownTableSyntax.row(header), MarkdownTableSyntax.delimiterRow(aligns)]
            + body.map(MarkdownTableSyntax.row)
        lines.replaceSubrange(tableLine..<end, with: rebuilt)
        return lines.joined(separator: "\n")
    }

    private static func cellTexts(_ line: String, count: Int) -> [String] {
        var cells = MarkdownTableSyntax.cells(in: line).prefix(count).map(\.text)
        while cells.count < count { cells.append("") }
        return Array(cells)
    }

    /// Removes the whole table, and one of the blank lines around it.
    private static func removing(_ range: Range<Int>, from lines: [String]) -> String {
        var lines = lines
        lines.removeSubrange(range)
        let index = range.lowerBound
        if index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).isEmpty,
           index == 0 || lines[index - 1].trimmingCharacters(in: .whitespaces).isEmpty {
            lines.remove(at: index)
        }
        return lines.joined(separator: "\n")
    }
}
