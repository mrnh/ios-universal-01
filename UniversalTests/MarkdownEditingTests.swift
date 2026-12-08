import Testing
@testable import Universal

/// Helpers to write text with a cursor (`|`) or selection (`«` … `»`) inline.
private func parse(_ marked: String) -> (text: String, selection: Range<Int>) {
    var text = ""
    var start: Int?
    var end: Int?
    for character in marked {
        switch character {
        case "|": start = text.count; end = text.count
        case "«": start = text.count
        case "»": end = text.count
        default: text.append(character)
        }
    }
    let lower = start ?? text.count
    return (text, lower..<(end ?? lower))
}

private func mark(_ edit: TextEdit) -> String {
    var chars = Array(edit.text)
    if edit.selection.isEmpty {
        chars.insert("|", at: edit.selection.lowerBound)
    } else {
        chars.insert("»", at: edit.selection.upperBound)
        chars.insert("«", at: edit.selection.lowerBound)
    }
    return String(chars)
}

struct ListContinuationTests {
    /// Simulates typing a line break at the cursor.
    private func pressReturn(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        var chars = Array(text)
        chars.insert("\n", at: selection.lowerBound)
        return MarkdownEditing.continueList(old: text, new: String(chars), cursor: selection.lowerBound).map(mark)
    }

    @Test func continuesBulletList() {
        #expect(pressReturn("- Milk|") == "- Milk\n- |")
        #expect(pressReturn("* Milk|\n* Bread") == "* Milk\n* |\n* Bread")
    }

    @Test func continuesNumberedListWithNextNumber() {
        #expect(pressReturn("1. One\n2. Two|") == "1. One\n2. Two\n3. |")
        #expect(pressReturn("9) Nine|") == "9) Nine\n10) |")
    }

    @Test func continuesTaskListUnchecked() {
        #expect(pressReturn("- [x] Done|") == "- [x] Done\n- [ ] |")
    }

    @Test func keepsIndentation() {
        #expect(pressReturn("- a\n  - b|") == "- a\n  - b\n  - |")
    }

    @Test func emptyItemEndsTheList() {
        #expect(pressReturn("- Milk\n- |") == "- Milk\n|")
        #expect(pressReturn("1. One\n2. |") == "1. One\n|")
        #expect(pressReturn("- [ ] |") == "|")
    }

    @Test func splittingAnItemContinuesTheList() {
        #expect(pressReturn("- Milk| and bread") == "- Milk\n- | and bread")
    }

    @Test func ignoresLinesThatAreNoListItems() {
        #expect(pressReturn("Just text|") == nil)
        #expect(pressReturn("-not a list|") == nil)
    }

    @Test func ignoresLineBreakInsideTheMarker() {
        #expect(pressReturn("-| Milk") == nil)
    }

    @Test func withoutCursorPrefersTheLineAboveAnExistingBreak() {
        // "- a\n- b" → "- a\n\n- b" could be a break after "a" or before "- b".
        let edit = MarkdownEditing.continueList(old: "- a\n- b", new: "- a\n\n- b")
        #expect(edit.map(mark) == "- a\n- |\n- b")
    }

    @Test func breakBeforeAnItemIsLeftAlone() {
        #expect(pressReturn("- a\n|- b") == nil)
    }

    @Test func ignoresOtherChanges() {
        #expect(MarkdownEditing.continueList(old: "- a", new: "- ab") == nil)
        #expect(MarkdownEditing.continueList(old: "- a", new: "- a\n\n") == nil)
        #expect(MarkdownEditing.continueList(old: "- a", new: "") == nil)
    }
}

struct ListFormattingTests {
    private func toggle(_ kind: MarkdownEditing.ListKind, _ marked: String) -> String {
        let (text, selection) = parse(marked)
        return mark(MarkdownEditing.toggleList(kind, in: text, selection: selection))
    }

    @Test func addsMarkerToCurrentLine() {
        #expect(toggle(.bullet, "Milk|") == "- Milk|")
        #expect(toggle(.task, "Mi|lk") == "- [ ] Mi|lk")
        #expect(toggle(.numbered, "|") == "1. |")
    }

    @Test func removesMarkerOfSameKind() {
        #expect(toggle(.bullet, "- Milk|") == "Milk|")
        #expect(toggle(.task, "- [x] Milk|") == "Milk|")
    }

    @Test func replacesOtherMarkers() {
        #expect(toggle(.numbered, "- Milk|") == "1. Milk|")
        #expect(toggle(.bullet, "## Title|") == "- Title|")
    }

    @Test func numbersSelectedLinesAndSkipsBlankOnes() {
        #expect(toggle(.numbered, "«a\nb\n\nc»") == "«1. a\n2. b\n\n3. c»")
    }

    @Test func removesMarkersWhenAllSelectedLinesHaveThem() {
        #expect(toggle(.bullet, "«- a\n- b»") == "«a\nb»")
    }

    @Test func keepsIndentation() {
        #expect(toggle(.task, "  - a|") == "  - [ ] a|")
    }

    @Test func onlyTouchesSelectedLines() {
        #expect(toggle(.bullet, "first\nsec|ond\nthird") == "first\n- sec|ond\nthird")
    }

    @Test func cursorInRemovedMarkerMovesToLineStart() {
        #expect(toggle(.bullet, "x\n-| a") == "x\n|a")
    }

    @Test func setsHeadingLevel() {
        let (text, selection) = parse("Title|")
        #expect(mark(MarkdownEditing.setHeading(level: 2, in: text, selection: selection)) == "## Title|")

        let (heading, cursor) = parse("# Title|")
        #expect(mark(MarkdownEditing.setHeading(level: 3, in: heading, selection: cursor)) == "### Title|")
        #expect(mark(MarkdownEditing.setHeading(level: 0, in: heading, selection: cursor)) == "Title|")

        let (item, itemCursor) = parse("- Item|")
        #expect(mark(MarkdownEditing.setHeading(level: 1, in: item, selection: itemCursor)) == "# Item|")
    }
}

struct InlineFormattingTests {
    private func wrap(_ marked: String, _ marker: String = "**") -> String {
        let (text, selection) = parse(marked)
        return mark(MarkdownEditing.toggleWrap(marker, in: text, selection: selection))
    }

    @Test func wrapsSelection() {
        #expect(wrap("a «word» b") == "a **«word»** b")
        #expect(wrap("«word»", "*") == "*«word»*")
    }

    @Test func insertsMarkersAtCursor() {
        #expect(wrap("a |") == "a **|**")
    }

    @Test func unwrapsWrappedSelection() {
        #expect(wrap("a **«word»** b") == "a «word» b")
    }
}

struct TaskToggleTests {
    @Test func togglesTaskOnLine() {
        let text = "Todo\n- [ ] Milk\n  * [x] Bread"

        #expect(MarkdownEditing.toggleTask(atLine: 1, in: text) == "Todo\n- [x] Milk\n  * [x] Bread")
        #expect(MarkdownEditing.toggleTask(atLine: 2, in: text) == "Todo\n- [ ] Milk\n  * [ ] Bread")
    }

    @Test func ignoresOtherLines() {
        #expect(MarkdownEditing.toggleTask(atLine: 0, in: "- Milk") == "- Milk")
        #expect(MarkdownEditing.toggleTask(atLine: 5, in: "- [ ] a") == "- [ ] a")
    }

    @Test func parserReportsSourceLinesOfTasks() {
        let document = MarkdownDocument(parsing: "# Todo\n\n- [ ] a\n- [x] b")

        guard case .list(let items) = document.blocks.last else {
            Issue.record("expected a list")
            return
        }
        #expect(items.map(\.line) == [2, 3])
    }
}
