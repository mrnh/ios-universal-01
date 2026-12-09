import XCTest

/// End-to-end tests of the main flows: create, read, update and delete notes.
/// Each test starts the app with an empty in-memory store.
@MainActor
final class NotesUITests: XCTestCase {
    private lazy var app: XCUIApplication = {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        return app
    }()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testCreateNoteWithMarkdown() {
        XCTAssertTrue(app.staticTexts["No Notes"].waitForExistence(timeout: 5))
        attachScreenshot(named: "1 Empty list")

        // The second "- " comes from list continuation.
        createNote(title: "Groceries", body: "Things to buy:\n- Milk\n**Bread**")
        XCTAssertEqual(bodyField.value as? String, "Things to buy:\n- Milk\n- **Bread**")
        attachScreenshot(named: "2 Editing")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Bread"].waitForExistence(timeout: 2), "markdown is rendered without asterisks")
        XCTAssertFalse(app.staticTexts["**Bread**"].exists)
        attachScreenshot(named: "3 Reading")

        goBack()
        XCTAssertTrue(firstCell.waitForExistence(timeout: 2))
        XCTAssertTrue(cell(0, contains: "Groceries"))
        attachScreenshot(named: "4 List")
    }

    func testTabBarSwitchesBetweenNotesAndTest() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        let notesTab = tabBar.buttons["Notes"]
        let testTab = tabBar.buttons["Test"]
        XCTAssertTrue(notesTab.exists)
        XCTAssertTrue(testTab.exists)
        XCTAssertTrue(notesTab.isSelected, "the app opens on the notes")
        XCTAssertTrue(app.staticTexts["No Notes"].exists)

        testTab.tap()
        XCTAssertTrue(app.navigationBars["Test"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["This tab is a placeholder for upcoming features."].exists)
        XCTAssertTrue(testTab.isSelected)
        XCTAssertFalse(notesTab.isSelected)
        attachScreenshot(named: "Test tab")

        notesTab.tap()
        XCTAssertTrue(app.navigationBars["Notes"].waitForExistence(timeout: 2))
        XCTAssertTrue(notesTab.isSelected)
    }

    func testOpenNoteSurvivesTabSwitch() {
        createNote(title: "Keep me", body: "Still here")
        app.buttons["Done"].tap()

        app.tabBars.buttons["Test"].tap()
        XCTAssertTrue(app.navigationBars["Test"].waitForExistence(timeout: 2))
        app.tabBars.buttons["Notes"].tap()

        XCTAssertTrue(app.staticTexts["Still here"].waitForExistence(timeout: 2), "the open note stays open")
    }

    func testUntouchedNewNoteIsDiscarded() {
        app.buttons["New Note"].firstMatch.tap()
        XCTAssertTrue(app.textFields["note.title"].waitForExistence(timeout: 2))

        goBack()

        XCTAssertTrue(app.staticTexts["No Notes"].waitForExistence(timeout: 2))
    }

    func testMostRecentlyChangedNoteComesFirst() {
        createNote(title: "Alpha", body: "First")
        goBack()
        createNote(title: "Beta", body: "Second")
        goBack()
        XCTAssertTrue(firstCell.waitForExistence(timeout: 2))
        XCTAssertTrue(cell(0, contains: "Beta"))

        // Edit the older note; it moves to the top.
        app.cells.element(boundBy: 1).tap()
        // Tapping the formatted text opens the editor.
        app.staticTexts["First"].tap()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        bodyField.typeText(" updated")
        app.buttons["Done"].tap()
        goBack()

        XCTAssertTrue(firstCell.waitForExistence(timeout: 2))
        XCTAssertTrue(cell(0, contains: "Alpha"))
    }

    func testDeleteNoteFromDetailView() {
        createNote(title: "Temporary", body: "Delete me")
        app.buttons["Done"].tap()

        app.buttons["More"].tap()
        app.buttons["Delete Note"].firstMatch.tap()
        attachScreenshot(named: "Delete confirmation")
        // The confirmation dialog has its own "Delete Note" button.
        let confirm = app.buttons.matching(identifier: "Delete Note").allElementsBoundByIndex.last!
        confirm.tap()

        XCTAssertTrue(app.staticTexts["No Notes"].waitForExistence(timeout: 3))
    }

    func testDeleteNoteBySwiping() {
        createNote(title: "Swipe me", body: "")
        goBack()
        XCTAssertTrue(firstCell.waitForExistence(timeout: 2))

        firstCell.swipeLeft()
        app.buttons["Delete"].tap()

        XCTAssertTrue(app.staticTexts["No Notes"].waitForExistence(timeout: 3))
    }


    func testCheckboxCanBeToggledInPreview() {
        createNote(title: "Tasks", body: "- [ ] Milk")
        app.buttons["Done"].tap()

        let checkbox = app.buttons["task.0"]
        XCTAssertTrue(checkbox.waitForExistence(timeout: 2))
        XCTAssertEqual(checkbox.value as? String, "Not done")

        checkbox.tap()
        XCTAssertEqual(checkbox.value as? String, "Done")
        sleep(1)
        attachScreenshot(named: "7 Checked task")

        tapEmptyArea()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        XCTAssertEqual(bodyField.value as? String, "- [x] Milk")
    }

    func testClosingKeyboardShowsFormattedText() {
        createNote(title: "Modes", body: "Get **fresh** bread")
        XCTAssertTrue(app.buttons["Done"].exists, "Done closes the keyboard while typing")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Get fresh bread"].waitForExistence(timeout: 2))
        XCTAssertFalse(bodyField.exists, "no editor without the keyboard")
        XCTAssertFalse(app.buttons["Done"].exists)
        XCTAssertFalse(app.buttons["Edit"].exists)
        attachScreenshot(named: "14 Formatted after keyboard closes")
    }

    func testTapPutsCursorWhereTapped() {
        createNote(title: "Cursor", body: "Get **fresh** bread")
        app.buttons["Done"].tap()

        // The start of the text.
        let text = app.staticTexts["Get fresh bread"]
        XCTAssertTrue(text.waitForExistence(timeout: 2))
        text.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0)).tap()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        bodyField.typeText("X")
        XCTAssertEqual(bodyField.value as? String, "XGet **fresh** bread")
        app.buttons["Done"].tap()

        // Right of the last word: the end, after the bold markers' line.
        let changed = app.staticTexts["XGet fresh bread"]
        XCTAssertTrue(changed.waitForExistence(timeout: 2))
        changed.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        bodyField.typeText("Y")
        XCTAssertEqual(bodyField.value as? String, "XGet **fresh** breadY")
        app.buttons["Done"].tap()

        // The title, at its start.
        let title = app.staticTexts["note.titleText"]
        XCTAssertTrue(title.waitForExistence(timeout: 2))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0)).tap()
        let titleField = app.textFields["note.title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 2))
        titleField.typeText("My ")
        XCTAssertEqual(titleField.value as? String, "My Cursor")
    }

    func testReturnContinuesAndEndsLists() {
        createNote(title: "List", body: "")
        bodyField.tap()

        typeSlowly(["- Milk", "\n", "Bread", "\n", "\n", "After"])
        XCTAssertEqual(bodyField.value as? String, "- Milk\n- Bread\nAfter")

        typeSlowly(["\n1. One", "\n", "Two"])
        XCTAssertEqual(bodyField.value as? String, "- Milk\n- Bread\nAfter\n1. One\n2. Two")
    }

    func testKeyboardToolbarFormatsText() {
        createNote(title: "Format", body: "Milk")

        XCTAssertTrue(app.buttons["Checklist"].waitForExistence(timeout: 2))
        attachScreenshot(named: "8 Keyboard toolbar")
        app.buttons["Checklist"].tap()
        XCTAssertEqual(bodyField.value as? String, "- [ ] Milk")

        app.buttons["Numbered List"].tap()
        XCTAssertEqual(bodyField.value as? String, "1. Milk")

        app.buttons["Text Style"].tap()
        app.buttons["Heading"].tap()
        XCTAssertEqual(bodyField.value as? String, "## Milk")

        app.buttons["Italic"].tap()
        XCTAssertEqual(bodyField.value as? String, "## Milk**")

        app.buttons["Done"].tap()
        XCTAssertFalse(app.buttons["Checklist"].waitForExistence(timeout: 1), "toolbar goes away with the keyboard")
    }

    func testAddAndRemovePhoto() throws {
        try addPhotosToNewNote(count: 1)
        attachScreenshot(named: "5 Photo")
        goBack()
        XCTAssertTrue(firstCell.waitForExistence(timeout: 2))
        attachScreenshot(named: "6 List with thumbnail")
        firstCell.tap()

        app.buttons["note.photo"].press(forDuration: 1.2)
        app.buttons["Remove Photo"].tap()
        XCTAssertFalse(app.buttons["note.photo"].waitForExistence(timeout: 2))
    }

    func testMultiplePhotosStackAndTitlePhoto() throws {
        try addPhotosToNewNote(count: 3)
        let stack = app.buttons["note.photo"]
        // The last added photo is shown on top once all three are processed.
        expect(stack, value: "3 of 3", timeout: 10)
        attachScreenshot(named: "12 Photo stack")

        stack.swipeLeft()
        XCTAssertEqual(stack.value as? String, "1 of 3")
        stack.swipeRight()
        XCTAssertEqual(stack.value as? String, "3 of 3")

        // The first photo is the title photo; make the third one the title photo instead.
        stack.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Set as Title Image"].waitForExistence(timeout: 2))
        attachScreenshot(named: "13 Photo menu")
        app.buttons["Set as Title Image"].tap()
        XCTAssertEqual(stack.value as? String, "1 of 3", "the title photo is now first and on top")

        stack.press(forDuration: 1.2)
        XCTAssertFalse(app.buttons["Set as Title Image"].exists)
        XCTAssertTrue(app.staticTexts["Title Image"].exists || app.buttons["Title Image"].exists)
        app.buttons["Remove Photo"].tap()
        XCTAssertEqual(stack.value as? String, "1 of 2")
    }

    func testImageContextMenu() throws {
        try addPhotosToNewNote(count: 1)

        let image = app.buttons["note.photo"]
        image.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Copy"].waitForExistence(timeout: 2))
        attachScreenshot(named: "9 Image menu")
        app.buttons["Copy"].tap()

        image.press(forDuration: 1.2)
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 2))
        XCTAssertTrue(paste.isEnabled, "the copied image can be pasted")
        paste.tap()
        XCTAssertTrue(image.waitForExistence(timeout: 10))

        image.press(forDuration: 1.2)
        app.buttons["Replace…"].tap()
        let picker = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow.photospicker")
        XCTAssertTrue(picker.images.matching(identifier: "PXGGridLayout-Info").firstMatch.waitForExistence(timeout: 10))
    }

    func testPhotoOpensFullScreen() throws {
        try addPhotosToNewNote(count: 1)
        attachScreenshot(named: "10 Photo preview")

        app.buttons["note.photo"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["photo.viewer"].exists)
        attachScreenshot(named: "11 Photo full screen")

        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["note.photo"].waitForExistence(timeout: 3))
    }

    func testTappingTaskTextTogglesIt() {
        createNote(title: "Tasks", body: "- [ ] Buy a very long list of groceries for the week")
        app.buttons["Done"].tap()

        let task = app.buttons["task.0"]
        XCTAssertTrue(task.waitForExistence(timeout: 2))
        // Tap near the end of the row, on the text rather than the checkbox.
        task.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertEqual(task.value as? String, "Done")
    }

    func testTables() {
        createNote(title: "Table", body: "Prices")
        app.buttons["Table"].tap()
        XCTAssertEqual(bodyField.value as? String, "Prices\n|  |  |\n| --- | --- |\n|  |  |")
        bodyField.typeText("Item")
        app.buttons["Done"].tap()

        // A 2x2 table with "+" to add a column and a row.
        XCTAssertTrue(cellExists(row: 0, column: 0))
        XCTAssertEqual(cell(row: 0, column: 0).label, "Item")
        XCTAssertTrue(cellExists(row: 1, column: 1))
        XCTAssertFalse(cellExists(row: 2, column: 0))
        app.buttons["table.addRow"].tap()
        XCTAssertTrue(cellExists(row: 2, column: 0))
        app.buttons["table.addColumn"].tap()
        XCTAssertTrue(cellExists(row: 0, column: 2))
        attachScreenshot(named: "15 Table")

        // Long-press a cell to delete its row or column.
        cell(row: 2, column: 0).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Delete Row"].waitForExistence(timeout: 2))
        attachScreenshot(named: "16 Table cell menu")
        app.buttons["Delete Row"].tap()
        XCTAssertFalse(cellExists(row: 2, column: 0))

        cell(row: 0, column: 2).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Delete Column"].waitForExistence(timeout: 2))
        app.buttons["Delete Column"].tap()
        XCTAssertFalse(cellExists(row: 0, column: 2))

        // Tapping a cell edits it.
        cell(row: 1, column: 1).tap()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        bodyField.typeText("3")
        XCTAssertEqual(bodyField.value as? String, "Prices\n| Item |  |\n| --- | --- |\n|  | 3 |")
    }

    func testLongCellWrapsWithoutWideningOtherColumns() {
        let url = "https://example.com/a/very/long/path/that/keeps/going/and/going"
        createNote(title: "Links", body: "| A | B |\n| --- | --- |\n| x | \(url) |")
        app.buttons["Done"].tap()

        let short = cell(row: 1, column: 0)
        let long = cell(row: 1, column: 1)
        XCTAssertTrue(long.waitForExistence(timeout: 2))
        attachScreenshot(named: "17 Table with long cell")

        XCTAssertLessThan(short.frame.width, 100, "the short column stays narrow")
        XCTAssertLessThanOrEqual(long.frame.width, 221, "the long column is capped")
        XCTAssertGreaterThan(long.frame.height, 60, "the long text wraps")
        XCTAssertEqual(short.frame.height, long.frame.height, accuracy: 1, "cells in a row are equally tall")
        XCTAssertEqual(cell(row: 0, column: 1).frame.width, long.frame.width, accuracy: 1, "columns line up")
    }

    func testAddAndEditLink() {
        createNote(title: "Links", body: "Visit ")

        // Add a link from the keyboard bar.
        app.buttons["Link"].tap()
        let url = app.textFields["link.url"]
        XCTAssertTrue(url.waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Add"].isEnabled, "nothing to add without an address")
        url.tap()
        url.typeText("apple.com")
        expect(url, value: "apple.com", timeout: 2)
        app.textFields["link.text"].tap()
        app.textFields["link.text"].typeText("Apple")
        XCTAssertTrue(app.buttons["Add"].isEnabled)
        attachScreenshot(named: "18 Add link")
        app.buttons["Add"].tap()
        XCTAssertTrue(bodyField.waitForExistence(timeout: 2))
        expect(bodyField, value: "Visit [Apple](https://apple.com)", timeout: 3)
        bodyField.typeText(" today")
        XCTAssertEqual(bodyField.value as? String, "Visit [Apple](https://apple.com) today", "typing goes on after the link")

        // Long-press the link in the formatted view to edit it.
        app.buttons["Done"].tap()
        let paragraph = app.staticTexts["Visit Apple today"]
        XCTAssertTrue(paragraph.waitForExistence(timeout: 2))
        paragraph.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Edit URL"].waitForExistence(timeout: 2))
        attachScreenshot(named: "19 Edit URL menu")
        app.buttons["Edit URL"].tap()

        let editURL = app.textFields["link.url"]
        XCTAssertTrue(editURL.waitForExistence(timeout: 2))
        XCTAssertEqual(editURL.value as? String, "https://apple.com")
        let editText = app.textFields["link.text"]
        XCTAssertEqual(editText.value as? String, "Apple")
        XCTAssertTrue(app.buttons["Remove Link"].exists)
        editText.tap()
        editText.typeText(" Inc")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Visit Apple Inc today"].waitForExistence(timeout: 2))
    }

    func testFormatsWhileTyping() {
        createNote(title: "Live", body: "")
        bodyField.tap()

        // The text stays markdown; what shows is formatted.
        typeSlowly(["# Big", "\n", "Some ", "**"])
        XCTAssertEqual(bodyField.value as? String, "# Big\nSome ****", "closing stars are added")
        XCTAssertTrue(app.buttons["Bold"].isSelected, "the bar shows bold at the cursor")
        typeSlowly(["bold", "**", " plain"])
        XCTAssertEqual(bodyField.value as? String, "# Big\nSome **bold** plain", "typing the closing stars steps over them")
        XCTAssertFalse(app.buttons["Bold"].isSelected)

        // Delete right after bold text removes its last letter, not a hidden star.
        typeSlowly([String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7)])
        XCTAssertEqual(bodyField.value as? String, "# Big\nSome **bol**")
        // Lit Bold at the end of bold text steps out of it.
        app.buttons["Bold"].tap()
        typeSlowly([" end", "\n", "- [ ] Task", "\n", "\n", "> Quote *it* and [link](https://apple.com)"])
        XCTAssertEqual(
            bodyField.value as? String,
            "# Big\nSome **bol** end\n- [ ] Task\n> Quote *it* and [link](https://apple.com)"
        )
        attachScreenshot(named: "20 Formatting while typing")
        app.textViews["note.body"].coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.02)).tap()
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: "21 Cursor on heading")
    }

    // MARK: Helpers

    private func cell(row: Int, column: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "table.cell.\(row).\(column)").firstMatch
    }

    private func cellExists(row: Int, column: Int) -> Bool {
        cell(row: row, column: column).waitForExistence(timeout: 1)
    }

    /// Taps the empty space below the note's text.
    private func tapEmptyArea() {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)).tap()
    }

    /// Creates a note and adds `count` photos from the simulator's library.
    private func addPhotosToNewNote(count: Int) throws {
        createNote(title: "With photo", body: "")
        app.buttons["Done"].tap()
        app.buttons["More"].tap()
        app.buttons["Add Photos"].tap()

        // The system photo picker runs in its own process.
        let picker = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow.photospicker")
        let photos = picker.images.matching(identifier: "PXGGridLayout-Info")
        guard photos.firstMatch.waitForExistence(timeout: 10), photos.count >= count else {
            throw XCTSkip("The simulator's photo library has fewer than \(count) photos.")
        }
        for index in 0..<count {
            photos.element(boundBy: index).tap()
        }
        picker.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["note.photo"].waitForExistence(timeout: 10))
    }

    private func expect(_ element: XCUIElement, value: String, timeout: TimeInterval) {
        let predicate = NSPredicate(format: "value == %@", value)
        let found = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [found], timeout: timeout), .completed, "expected value \(value), got \(element.value ?? "nil")")
    }

    private func typeSlowly(_ chunks: [String]) {
        for chunk in chunks {
            bodyField.typeText(chunk)
            Thread.sleep(forTimeInterval: 0.3)
        }
    }

    private var bodyField: XCUIElement {
        app.textViews["note.body"].exists ? app.textViews["note.body"] : app.textFields["note.body"]
    }


    private var firstCell: XCUIElement {
        app.cells.element(boundBy: 0)
    }

    /// Whether the list cell at `index` shows `text`. The row combines its texts into one element.
    private func cell(_ index: Int, contains text: String) -> Bool {
        app.cells.element(boundBy: index)
            .descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text))
            .firstMatch
            .exists
    }

    private func createNote(title: String, body: String) {
        app.buttons["New Note"].firstMatch.tap()

        let titleField = app.textFields["note.title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 2))
        titleField.typeText(title)

        guard !body.isEmpty else { return }
        let bodyField = app.textViews["note.body"].exists ? app.textViews["note.body"] : app.textFields["note.body"]
        bodyField.tap()
        bodyField.typeText(body)
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
