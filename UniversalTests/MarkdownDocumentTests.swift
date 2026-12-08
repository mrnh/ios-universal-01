import Testing
@testable import Universal

struct MarkdownDocumentTests {
    private typealias Item = MarkdownDocument.ListItem

    private func blocks(_ markdown: String) -> [MarkdownDocument.Block] {
        MarkdownDocument(parsing: markdown).blocks
    }

    @Test func emptyTextHasNoBlocks() {
        #expect(blocks("").isEmpty)
        #expect(blocks("\n  \n").isEmpty)
    }

    @Test func parsesHeadings() {
        #expect(blocks("# One\n### Three ###\n###### Six") == [
            .heading(level: 1, text: "One"),
            .heading(level: 3, text: "Three"),
            .heading(level: 6, text: "Six"),
        ])
    }

    @Test func hashWithoutSpaceIsNotAHeading() {
        #expect(blocks("#hashtag") == [.paragraph("#hashtag")])
        #expect(blocks("####### seven") == [.paragraph("####### seven")])
    }

    @Test func keepsLineBreaksInParagraphsAndSplitsOnBlankLines() {
        #expect(blocks("Line one\nLine **two**\n\nNext") == [
            .paragraph("Line one\nLine **two**"),
            .paragraph("Next"),
        ])
    }

    @Test func parsesBulletListsWithNesting() {
        #expect(blocks("- a\n* b\n  + c\n    - d\n- e") == [
            .list([
                Item(marker: .bullet, level: 0, text: "a", line: 0),
                Item(marker: .bullet, level: 0, text: "b", line: 1),
                Item(marker: .bullet, level: 1, text: "c", line: 2),
                Item(marker: .bullet, level: 2, text: "d", line: 3),
                Item(marker: .bullet, level: 0, text: "e", line: 4),
            ]),
        ])
    }

    @Test func parsesNumberedAndTaskItems() {
        #expect(blocks("1. one\n2) two\n- [ ] open\n- [X] done") == [
            .list([
                Item(marker: .number(1), level: 0, text: "one", line: 0),
                Item(marker: .number(2), level: 0, text: "two", line: 1),
                Item(marker: .task(isDone: false), level: 0, text: "open", line: 2),
                Item(marker: .task(isDone: true), level: 0, text: "done", line: 3),
            ]),
        ])
    }

    @Test func dashWithoutSpaceIsNotAListItem() {
        #expect(blocks("-not a list\n1.5 kg") == [.paragraph("-not a list\n1.5 kg")])
    }

    @Test func parsesQuotes() {
        #expect(blocks("> first\n>second\n\nafter") == [
            .quote("first\nsecond"),
            .paragraph("after"),
        ])
    }

    @Test func parsesFencedCodeWithoutInterpretingContent() {
        #expect(blocks("```swift\nlet a = 1\n# not a heading\n```\ntext") == [
            .code(language: "swift", text: "let a = 1\n# not a heading"),
            .paragraph("text"),
        ])
    }

    @Test func unclosedCodeFenceRunsToTheEnd() {
        #expect(blocks("~~~\ncode\nmore") == [.code(language: nil, text: "code\nmore")])
    }

    @Test func parsesThematicBreaks() {
        #expect(blocks("a\n\n---\n* * *\n___") == [
            .paragraph("a"),
            .thematicBreak,
            .thematicBreak,
            .thematicBreak,
        ])
    }

    @Test func blockStartEndsAParagraph() {
        #expect(blocks("Intro\n- item\n# Title") == [
            .paragraph("Intro"),
            .list([Item(marker: .bullet, level: 0, text: "item", line: 1)]),
            .heading(level: 1, text: "Title"),
        ])
    }

    @Test func handlesWindowsLineEndings() {
        #expect(blocks("# A\r\nb") == [.heading(level: 1, text: "A"), .paragraph("b")])
    }
}

struct MarkdownPreviewTextTests {
    @Test func removesMarkdownSyntax() {
        let markdown = "# Title\nSome **bold** and [a link](https://example.com).\n\n- [x] Task\n> Quote"

        #expect(MarkdownDocument.previewText(for: markdown) == "Title Some bold and a link. Task Quote")
    }

    @Test func shortensLongText() {
        let preview = MarkdownDocument.previewText(for: String(repeating: "word ", count: 100), maxLength: 20)

        #expect(preview.count <= 21)
        #expect(preview.hasSuffix("…"))
    }

    @Test func emptyForBlankText() {
        #expect(MarkdownDocument.previewText(for: " \n---\n").isEmpty)
    }

    @Test func inlineMarkdownBecomesAttributes() {
        let attributed = MarkdownInline.attributedString(from: "a **b** `c`")

        #expect(String(attributed.characters) == "a b c")
    }
}
