import Foundation
import Testing
@testable import Universal

struct MarkdownLinksTests {
    @Test func findsInlineAndBareLinks() {
        let text = "See [the **shop**](https://shop.example \"Shop\") or https://example.com/a?b=1. ![img](x.png)"
        let links = MarkdownLinks.links(in: text)

        #expect(links.map(\.text) == ["the **shop**", "https://example.com/a?b=1"])
        #expect(links.map(\.url) == ["https://shop.example", "https://example.com/a?b=1"])
        let first = links[0]
        #expect(String(Array(text)[first.range]) == "[the **shop**](https://shop.example \"Shop\")")
    }

    @Test func linkAtOffset() {
        let text = "Go to [Apple](https://apple.com) now"
        #expect(MarkdownLinks.link(at: 7, in: text)?.url == "https://apple.com")
        #expect(MarkdownLinks.link(at: 2, in: text) == nil)
    }

    @Test func linkAtOffsetFromFormattedView() throws {
        // A tap on the link text in the formatted view maps to the text's first character.
        let markdown = "Go to [**Apple**](https://apple.com) now"
        let rendered = MarkdownInline.attributedString(from: markdown, sourcePositions: true)
        let source = try #require(MarkdownDocument(parsing: markdown).sources.first ?? nil)
        let offset = MarkdownSourceMap.sourceOffset(
            renderedIndex: "Go to ".count, rendered: rendered, blockText: markdown, source: source, in: markdown
        )
        #expect(MarkdownLinks.link(at: offset, in: markdown)?.text == "**Apple**")
    }

    @Test func buildsMarkdown() {
        #expect(MarkdownLinks.markdown(text: "Shop", url: "shop.example") == "[Shop](https://shop.example)")
        #expect(MarkdownLinks.markdown(text: " ", url: "https://a.b") == "[https://a.b](https://a.b)")
        #expect(MarkdownLinks.markdown(text: "a [b]", url: "mailto:x@y.z") == "[a \\[b\\]](mailto:x@y.z)")
        #expect(MarkdownLinks.markdown(text: "Doc", url: "https://a.b/my file") == "[Doc](https://a.b/my%20file)")
    }

    @Test func insertsAtSelection() {
        let edit = MarkdownLinks.insertLink(text: "Apple", url: "apple.com", in: "Visit here.", selection: 6..<10)
        #expect(edit.text == "Visit [Apple](https://apple.com).")
        #expect(edit.selection == 32..<32)
    }

    @Test func replacesAndRemoves() throws {
        let text = "A https://old.example B"
        let link = try #require(MarkdownLinks.link(at: 3, in: text))
        #expect(MarkdownLinks.replace(link, text: "New", url: "https://new.example", in: text)
            == "A [New](https://new.example) B")

        let inline = "A [Old](https://old.example) B"
        let inlineLink = try #require(MarkdownLinks.link(at: 3, in: inline))
        #expect(MarkdownLinks.remove(inlineLink, in: inline) == "A Old B")
        #expect(MarkdownLinks.displayText("a \\[b\\]") == "a [b]")
    }
}
