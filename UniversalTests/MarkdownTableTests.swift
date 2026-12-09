import Foundation
import Testing
@testable import Universal

struct MarkdownTableTests {
    private typealias Cell = MarkdownDocument.Table.Cell

    private func table(_ markdown: String, block: Int = 0) throws -> MarkdownDocument.Table {
        let document = MarkdownDocument(parsing: markdown)
        guard document.blocks.indices.contains(block), case .table(let table) = document.blocks[block] else {
            Issue.record("no table in \(document.blocks)")
            throw CancellationError()
        }
        return table
    }

    // MARK: Parsing

    @Test func parsesHeaderAlignmentsAndRows() throws {
        let parsed = try table("| Item | Price | Note |\n| :-- | --: | :-: |\n| Tea | **3** | hot |\n| Milk | 1 |")

        #expect(parsed.header.map(\.text) == ["Item", "Price", "Note"])
        #expect(parsed.alignments == [.leading, .trailing, .center])
        #expect(parsed.rows.map { $0.map(\.text) } == [["Tea", "**3**", "hot"], ["Milk", "1", ""]])
        #expect(parsed.line == 0)
    }

    @Test func tableWithoutOuterPipesAndEscapedPipe() throws {
        let parsed = try table("a | b\n--- | ---\nx \\| y | z")
        #expect(parsed.header.map(\.text) == ["a", "b"])
        #expect(parsed.rows.map { $0.map(\.text) } == [["x \\| y", "z"]])
    }

    @Test func tableInterruptsParagraphAndEndsAtPlainLine() throws {
        let markdown = "Prices:\n| A | B |\n| --- | --- |\n| 1 | 2 |\nAfter"
        let blocks = MarkdownDocument(parsing: markdown).blocks
        #expect(blocks.count == 3)
        #expect(blocks.first == .paragraph("Prices:"))
        #expect(blocks.last == .paragraph("After"))
        #expect(try table(markdown, block: 1).line == 1)
    }

    @Test func pipeWithoutDelimiterRowIsText() {
        #expect(MarkdownDocument(parsing: "a | b\nc | d").blocks == [.paragraph("a | b\nc | d")])
    }

    @Test func cellSourcesPointAtCellText() throws {
        let markdown = "| Item |  |\n| --- | --- |\n|  Tea | x |"
        let parsed = try table(markdown)
        let rendered = MarkdownInline.attributedString(from: "Tea", sourcePositions: true)
        let teaEnd = MarkdownSourceMap.sourceOffset(
            renderedIndex: 3, rendered: rendered, blockText: "Tea", source: parsed.rows[0][0].source, in: markdown
        )
        #expect(teaEnd == Array(markdown).firstIndex(of: "a")! + 1)

        // An empty cell: typing there goes inside the cell.
        let empty = parsed.header[1].source.lineStarts[0]
        #expect(empty.line == 0)
        // Between the two spaces of "|  |", so typed text gets a space on both sides.
        #expect(empty.column == "| Item | ".count)
    }

    @Test func previewTextIncludesCells() {
        #expect(MarkdownDocument.previewText(for: "| A | B |\n| - | - |\n| 1 | **2** |") == "A B 1 2")
    }

    // MARK: Inserting

    private func insert(_ markdownWithCursor: String) -> (String, String) {
        let cursor = Array(markdownWithCursor).firstIndex(of: "|")!
        var text = markdownWithCursor
        text.remove(at: text.index(text.startIndex, offsetBy: cursor))
        let edit = MarkdownTableEditing.insertTable(in: text, selection: cursor..<cursor)
        var result = edit.text
        result.insert("^", at: result.index(result.startIndex, offsetBy: edit.selection.lowerBound))
        return (edit.text, result)
    }

    @Test func insertsTableOnEmptyLine() {
        let (_, marked) = insert("Intro\n|\nEnd")
        #expect(marked == "Intro\n| ^ |  |\n| --- | --- |\n|  |  |\n\nEnd")
    }

    @Test func insertsTableBelowLineWithText() {
        let (_, marked) = insert("Shopping li|st")
        #expect(marked == "Shopping list\n| ^ |  |\n| --- | --- |\n|  |  |")
    }

    @Test func insertedTableParsesAsTwoByTwo() throws {
        let (text, _) = insert("Notes|")
        let parsed = try table(text, block: 1)
        #expect(parsed.header.count == 2)
        #expect(parsed.rows.count == 1)
    }

    // MARK: Changing

    private let sample = "Top\n\n| A | B |\n| :-: | --- |\n| 1 | 2 |\n| 3 | 4 |\n\nEnd"

    @Test func addsRowAndColumn() {
        let withRow = MarkdownTableEditing.apply(.addRow, toTableAt: 2, in: sample)
        #expect(withRow == "Top\n\n| A | B |\n| :-: | --- |\n| 1 | 2 |\n| 3 | 4 |\n|  |  |\n\nEnd")

        let withColumn = MarkdownTableEditing.apply(.addColumn, toTableAt: 2, in: sample)
        #expect(withColumn == "Top\n\n| A | B |  |\n| :-: | --- | --- |\n| 1 | 2 |  |\n| 3 | 4 |  |\n\nEnd")
    }

    @Test func deletesRows() {
        #expect(MarkdownTableEditing.apply(.deleteRow(1), toTableAt: 2, in: sample)
            == "Top\n\n| A | B |\n| :-: | --- |\n| 3 | 4 |\n\nEnd")
        // Deleting the header row makes the first body row the header.
        #expect(MarkdownTableEditing.apply(.deleteRow(0), toTableAt: 2, in: sample)
            == "Top\n\n| 1 | 2 |\n| :-: | --- |\n| 3 | 4 |\n\nEnd")
    }

    @Test func deletesColumns() {
        #expect(MarkdownTableEditing.apply(.deleteColumn(0), toTableAt: 2, in: sample)
            == "Top\n\n| B |\n| --- |\n| 2 |\n| 4 |\n\nEnd")
    }

    @Test func deletingLastRowOrColumnRemovesTable() {
        let small = "Top\n\n| A |\n| --- |\n\nEnd"
        #expect(MarkdownTableEditing.apply(.deleteRow(0), toTableAt: 2, in: small) == "Top\n\nEnd")
        #expect(MarkdownTableEditing.apply(.deleteColumn(0), toTableAt: 2, in: small) == "Top\n\nEnd")
    }

    @Test func wrongLineChangesNothing() {
        #expect(MarkdownTableEditing.apply(.addRow, toTableAt: 0, in: sample) == sample)
        #expect(MarkdownTableEditing.apply(.addRow, toTableAt: 99, in: sample) == sample)
    }
}
