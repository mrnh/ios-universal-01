import Foundation
import Testing
@testable import Universal

struct LiveMarkdownTests {
    private func kinds(_ text: String) -> [LiveMarkdown.InlineKind] {
        LiveMarkdown.parse(text).inlines.map(\.kind)
    }

    private func content(_ text: String, _ inline: LiveMarkdown.Inline) -> String {
        (text as NSString).substring(with: inline.content)
    }

    // MARK: Parsing

    @Test func headingsHideTheirMarker() {
        let doc = LiveMarkdown.parse("# Title\n## Sub\n#nope")
        #expect(doc.blocks[0].kind == .heading(1))
        #expect(doc.blocks[0].marker == NSRange(location: 0, length: 2))
        #expect(doc.blocks[0].content == NSRange(location: 2, length: 5))
        #expect(doc.blocks[1].kind == .heading(2))
        #expect(doc.blocks[2].kind == .paragraph)
    }

    @Test func listsAndQuotes() {
        let doc = LiveMarkdown.parse("- a\n  - [x] b\n3. c\n> d")
        #expect(doc.blocks[0].kind == .bullet)
        #expect(doc.blocks[1].kind == .task(done: true))
        #expect(doc.blocks[1].marker == NSRange(location: 6, length: 6))
        #expect(doc.blocks[2].kind == .numbered)
        #expect(!doc.blocks[2].hidesMarker)
        #expect(doc.blocks[3].kind == .quote)
        #expect(doc.blocks[3].hidesMarker)
    }

    @Test func emphasis() {
        let text = "a **bold** and *it* and ***both*** and ~~gone~~"
        let doc = LiveMarkdown.parse(text)
        #expect(doc.inlines.map(\.kind) == [.bold, .italic, .boldItalic, .strikethrough])
        #expect(doc.inlines.map { content(text, $0) } == ["bold", "it", "both", "gone"])
    }

    @Test func nestedEmphasis() {
        #expect(kinds("**a *b* c**") == [.bold, .italic])
    }

    @Test func notEmphasis() {
        #expect(kinds("2 * 3 * 4").isEmpty)
        #expect(kinds("snake_case_name").isEmpty)
        #expect(kinds("**open only").isEmpty)
    }

    @Test func emptyPairFromTyping() {
        let doc = LiveMarkdown.parse("a ****")
        #expect(doc.inlines.count == 1)
        #expect(doc.inlines[0].kind == .bold)
        #expect(doc.inlines[0].content == NSRange(location: 4, length: 0))
    }

    @Test func codeAndLinks() {
        let text = "`**x**` [Apple](https://apple.com) https://swift.org."
        let doc = LiveMarkdown.parse(text)
        #expect(doc.inlines.map(\.kind) == [.code, .link, .bareLink])
        #expect(doc.inlines[1].url == "https://apple.com")
        #expect(content(text, doc.inlines[1]) == "Apple")
        #expect(doc.inlines[2].url == "https://swift.org")
    }

    @Test func codeBlocksAndTablesAreNotFormatted() {
        let doc = LiveMarkdown.parse("```\n**x**\n```\n| a | b |\n| - | - |\n| **c** | d |")
        #expect(doc.blocks.map(\.kind) == [.codeFence, .code, .codeFence, .table, .table, .table])
        #expect(doc.inlines.isEmpty)
    }

    @Test func emojiOffsetsAreUTF16() {
        let text = "😀 **b**"
        let doc = LiveMarkdown.parse(text)
        #expect(content(text, doc.inlines[0]) == "b")
    }

    @Test func emptyItalicFromButton() {
        let doc = LiveMarkdown.parse("Milk**")
        #expect(doc.inlines.map(\.kind) == [.italic])
        #expect(doc.inlines[0].content == NSRange(location: 5, length: 0))
        #expect(type("x", into: "Milk**", at: 5) == .none, "typing inside does not add more symbols")
    }

    // MARK: Typing

    private func type(_ typed: String, into text: String, at cursor: Int, revealed: Int? = nil) -> LiveMarkdownTyping.Action {
        LiveMarkdownTyping.change(
            in: text, range: NSRange(location: cursor, length: 0), replacement: typed,
            document: LiveMarkdown.parse(text), revealed: revealed
        )
    }

    private func delete(in text: String, at cursor: Int, revealed: Int? = nil) -> LiveMarkdownTyping.Action {
        LiveMarkdownTyping.change(
            in: text, range: NSRange(location: cursor - 1, length: 1), replacement: "",
            document: LiveMarkdown.parse(text), revealed: revealed
        )
    }

    private func applying(_ action: LiveMarkdownTyping.Action, to text: String) -> (String, Int)? {
        guard case .edit(let edit) = action else { return nil }
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        return (result, edit.selection.location)
    }

    @Test func typingTwoStarsAddsTheClosingPair() {
        let result = applying(type("*", into: "Hi *", at: 4), to: "Hi *")
        #expect(result?.0 == "Hi ****")
        #expect(result?.1 == 5)
    }

    @Test func typingTheClosingStarsMovesOverThem() {
        #expect(type("*", into: "**bold**", at: 6) == .move(7))
        #expect(type("*", into: "**bold**", at: 7) == .move(8))
    }

    @Test func letterAfterLoneStarClosesItalic() {
        let result = applying(type("h", into: "say *", at: 5), to: "say *")
        #expect(result?.0 == "say *h*")
        #expect(result?.1 == 6)
        #expect(type("3", into: "2*", at: 2) == .none, "multiplication stays as typed")
        #expect(type("x", into: "* ", at: 2) == .none, "a list marker is not italic")
    }

    @Test func noAutoClosingInCode() {
        #expect(type("*", into: "```\n*", at: 5) == .none)
    }

    @Test func deleteAtStartOfFormattedTextReveals() {
        #expect(delete(in: "a **bold**", at: 4) == .reveal(2))
        #expect(delete(in: "# Title", at: 2) == .reveal(0))
        #expect(delete(in: "- [ ] task", at: 6) == .reveal(0))
        #expect(delete(in: "a **bold**", at: 4, revealed: 2) == .none, "once shown, symbols delete normally")
    }

    @Test func deleteAfterFormattedTextDeletesLastLetter() {
        let result = applying(delete(in: "**bold** x", at: 8), to: "**bold** x")
        #expect(result?.0 == "**bol** x")
        #expect(result?.1 == 5)
    }

    @Test func deleteInEmptyPairRemovesIt() {
        let result = applying(delete(in: "a ****", at: 4), to: "a ****")
        #expect(result?.0 == "a ")
        #expect(result?.1 == 2)
    }

    @Test func cursorSkipsHiddenSymbols() {
        let doc = LiveMarkdown.parse("a **b**")
        #expect(LiveMarkdownTyping.snappedCursor(3, previous: 2, document: doc, revealed: nil) == 4)
        #expect(LiveMarkdownTyping.snappedCursor(3, previous: 4, document: doc, revealed: nil) == 2)
        #expect(LiveMarkdownTyping.snappedCursor(6, previous: 5, document: doc, revealed: nil) == 7)
        #expect(LiveMarkdownTyping.snappedCursor(3, previous: 2, document: doc, revealed: 2) == 3)
        let heading = LiveMarkdown.parse("# Title")
        #expect(LiveMarkdownTyping.snappedCursor(0, previous: 5, document: heading, revealed: nil) == 2)
    }

    @Test func autocorrectKeepsHiddenSymbols() {
        let text = "a **bol** b"
        let doc = LiveMarkdown.parse(text)
        // A correction of "bol**" to "bold" leaves the closing stars alone.
        #expect(LiveMarkdownTyping.rangeSparingHiddenSymbols(NSRange(location: 4, length: 5), replacement: "bold", in: text, document: doc, revealed: nil)
            == NSRange(location: 4, length: 3))
        #expect(LiveMarkdownTyping.rangeSparingHiddenSymbols(NSRange(location: 4, length: 3), replacement: "bold", in: text, document: doc, revealed: nil)
            == NSRange(location: 4, length: 3))
    }

    // MARK: Formatting bar

    @Test func formatStateAtCursor() {
        let doc = LiveMarkdown.parse("## A **b *c***")
        let state = LiveMarkdownTyping.formatState(at: NSRange(location: 10, length: 0), in: doc)
        #expect(state.isBold)
        #expect(state.isItalic)
        #expect(state.headingLevel == 2)
        #expect(LiveMarkdownTyping.formatState(at: NSRange(location: 4, length: 0), in: doc).isBold == false)
    }

    private func toggle(bold: Bool, _ text: String, _ selection: NSRange) -> (String, NSRange) {
        let edit = LiveMarkdownTyping.toggle(bold: bold, in: text, selection: selection, document: LiveMarkdown.parse(text))
        return ((text as NSString).replacingCharacters(in: edit.range, with: edit.replacement), edit.selection)
    }

    @Test func boldButton() {
        #expect(toggle(bold: true, "a b", NSRange(location: 2, length: 1)) == ("a **b**", NSRange(location: 4, length: 1)))
        #expect(toggle(bold: true, "a ", NSRange(location: 2, length: 0)) == ("a ****", NSRange(location: 4, length: 0)))
        // Lit: removes bold from the word at the cursor…
        #expect(toggle(bold: true, "a **bold**", NSRange(location: 5, length: 0)) == ("a bold", NSRange(location: 3, length: 0)))
        // …but at its end, steps out to type on unformatted.
        #expect(toggle(bold: true, "a **bold**", NSRange(location: 8, length: 0)) == ("a **bold**", NSRange(location: 10, length: 0)))
        #expect(toggle(bold: true, "a ****", NSRange(location: 4, length: 0)) == ("a ", NSRange(location: 2, length: 0)))
    }

    @Test func italicButtonKeepsBold() {
        #expect(toggle(bold: false, "***x***", NSRange(location: 3, length: 1)) == ("**x**", NSRange(location: 2, length: 1)))
    }
}
