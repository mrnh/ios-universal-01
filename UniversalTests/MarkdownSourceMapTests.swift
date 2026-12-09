import Foundation
import Testing
@testable import Universal

/// Taps in the preview are traced back to the markdown: a position in a block's rendered
/// text must map to the same visible character in the source.
struct MarkdownSourceMapTests {
    /// The source offset for the rendered position right before `marker` in the block
    /// (the rendered text has no marker; it is removed before rendering).
    private func offset(block blockIndex: Int = 0, item: Int? = nil, in markdown: String, renderedPrefix: String) throws -> Int {
        let document = MarkdownDocument(parsing: markdown)
        let text: String
        let source: MarkdownDocument.TextSource
        switch document.blocks[blockIndex] {
        case .heading(_, let value), .paragraph(let value), .quote(let value), .code(_, let value):
            text = value
            source = try #require(document.sources[blockIndex])
        case .list(let items):
            let listItem = items[item ?? 0]
            text = listItem.text
            source = listItem.source
        case .thematicBreak, .table:
            Issue.record("no text")
            return -1
        }
        let rendered = MarkdownInline.attributedString(from: text, sourcePositions: true)
        let renderedString = String(rendered.characters)
        #expect(renderedString.hasPrefix(renderedPrefix), "rendered: \(renderedString)")
        return MarkdownSourceMap.sourceOffset(
            renderedIndex: renderedPrefix.count, rendered: rendered, blockText: text, source: source, in: markdown
        )
    }

    /// Where `marker` would be inserted in `markdown`, which contains it once at the expected spot.
    private func expected(_ markdownWithCursor: String) -> (String, Int) {
        let index = markdownWithCursor.firstIndex(of: "|")!
        var text = markdownWithCursor
        text.remove(at: index)
        return (text, markdownWithCursor.distance(from: markdownWithCursor.startIndex, to: index))
    }

    @Test func plainParagraph() throws {
        let (markdown, cursor) = expected("Hello wo|rld")
        #expect(try offset(in: markdown, renderedPrefix: "Hello wo") == cursor)
    }

    @Test func boldAndLinksSkipSyntax() throws {
        let (markdown, cursor) = expected("Get **fresh** bread at [the sh|op](https://example.com) today")
        #expect(try offset(in: markdown, renderedPrefix: "Get fresh bread at the sh") == cursor)

        let (after, afterCursor) = expected("Get **fresh** br|ead")
        #expect(try offset(in: after, renderedPrefix: "Get fresh br") == afterCursor)
    }

    @Test func secondLineOfParagraph() throws {
        let (markdown, cursor) = expected("# Title\n\nFirst line\n  Second *li|ne*")
        #expect(try offset(block: 1, in: markdown, renderedPrefix: "First line\nSecond li") == cursor)
    }

    @Test func endOfBlock() throws {
        let (markdown, cursor) = expected("Intro\n\nDone **now**|\n\nMore")
        #expect(try offset(block: 1, in: markdown, renderedPrefix: "Done now") == cursor)
    }

    @Test func headingSkipsHashes() throws {
        let (markdown, cursor) = expected("Intro\n\n## Sho|pping")
        #expect(try offset(block: 1, in: markdown, renderedPrefix: "Sho") == cursor)
    }

    @Test func listItems() throws {
        let (markdown, cursor) = expected("- Apples\n  - [ ] Whole *gr|ain*\n1. Tea")
        #expect(try offset(item: 1, in: markdown, renderedPrefix: "Whole gr") == cursor)
    }

    @Test func quoteAndCode() throws {
        let (quote, quoteCursor) = expected("> One\n> Tw|o")
        #expect(try offset(in: quote, renderedPrefix: "One\nTw") == quoteCursor)

        let (code, codeCursor) = expected("```\nlet a = 1\nlet **b|**\n```")
        let document = MarkdownDocument(parsing: code)
        guard case .code(_, let text) = document.blocks[0] else { Issue.record("no code"); return }
        // Code is not rendered as markdown, so its characters map one to one.
        let rendered = AttributedString(text)
        let source = try #require(document.sources[0])
        let index = "let a = 1\nlet **b".count
        #expect(MarkdownSourceMap.sourceOffset(renderedIndex: index, rendered: rendered, blockText: text, source: source, in: code) == codeCursor)
    }

    @Test func nonASCIICharacters() throws {
        let (markdown, cursor) = expected("Grüße **schön** à bi|entôt")
        #expect(try offset(in: markdown, renderedPrefix: "Grüße schön à bi") == cursor)
    }
}
