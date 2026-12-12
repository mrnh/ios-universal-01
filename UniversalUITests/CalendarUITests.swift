import XCTest

/// The Calendar tab in each permission state, with fake calendar data
/// (`-calendar-sample`) so the results do not depend on the simulator's calendars.
@MainActor
final class CalendarUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(sample: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-calendar-sample", sample]
        app.launch()
        let tab = app.tabBars.buttons["Calendar"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        XCTAssertTrue(tab.isSelected)
        return app
    }

    func testWeekGridShowsEventsAndOpensDetails() {
        let app = launch(sample: "fullAccess")

        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2), "timed event in its day column")
        XCTAssertTrue(app.buttons["week.allDay.offsite"].exists, "all-day bar")
        XCTAssertTrue(app.buttons["week.event.party-4"].exists && app.buttons["week.event.party-5"].exists,
                      "an event over midnight shows on both days")
        XCTAssertTrue(app.buttons["week.event.market-6"].exists, "all seven days are on screen")
        assertOnScreen(app.buttons["week.event.market-6"], in: app)
        assertOnScreen(app.buttons["week.event.party-5"], in: app)
        XCTAssertFalse(app.buttons["week.today"].exists, "no Today button on the current week")
        attach(app, "Week")

        XCTAssertTrue(app.staticTexts["week.preview.month"].exists, "without a selection the bar shows the month")
        XCTAssertTrue(app.staticTexts["week.preview.weekNumber"].label.hasPrefix("Week "), "and the week number")
        XCTAssertFalse(app.navigationBars.firstMatch.exists, "the week view has no bar on top")
        XCTAssertFalse(app.buttons["week.next"].exists || app.buttons["week.previous"].exists, "no arrow buttons")
        XCTAssertGreaterThan(app.buttons["week.calendars"].frame.minX, app.staticTexts["week.preview.month"].frame.maxX,
                             "the filter sits at the right end of the bar")
        app.buttons["week.event.book-3"].tap()
        XCTAssertTrue(app.buttons["week.preview"].waitForExistence(timeout: 2), "tapping an event fills the bar")
        XCTAssertFalse(app.buttons["week.calendars"].exists, "the bar hides its buttons while an event is selected")
        XCTAssertFalse(app.staticTexts["calendar.detail.title"].exists, "and does not open the details yet")
        XCTAssertTrue(app.buttons["week.event.book-3"].isSelected, "the tapped event is highlighted")
        XCTAssertTrue(hasText("Book Club", in: app.buttons["week.preview"]))
        XCTAssertTrue(hasText("19:00", in: app.buttons["week.preview"]) || hasText("7:00", in: app.buttons["week.preview"]))
        attach(app, "Selected")

        app.buttons["week.preview"].tap()
        XCTAssertTrue(app.staticTexts["calendar.detail.title"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.staticTexts["calendar.detail.title"].label, "Book Club")
        XCTAssertTrue(hasText("Friends", in: app), "calendar name")
        XCTAssertTrue(hasText("Chapter 4 to 7.", in: app), "notes")
        XCTAssertTrue(hasText("Alex", in: app), "organizer")
        attach(app, "Details")
    }

    func testSelectingShowsPlaceAndCanBeCleared() {
        let app = launch(sample: "fullAccess")
        XCTAssertTrue(app.buttons["week.event.dentist-1"].waitForExistence(timeout: 2))

        app.buttons["week.event.dentist-1"].tap()
        let bar = app.buttons["week.preview"]
        XCTAssertTrue(bar.waitForExistence(timeout: 2))
        XCTAssertTrue(hasText("Dentist", in: bar))
        XCTAssertTrue(hasText("Hauptstraße 12, Berlin", in: bar), "place")

        app.buttons["week.allDay.offsite"].tap()
        XCTAssertTrue(hasText("Team Offsite", in: bar), "another tap switches the selection")
        XCTAssertFalse(app.buttons["week.event.dentist-1"].isSelected)
        XCTAssertTrue(app.buttons["week.allDay.offsite"].isSelected)

        app.buttons["week.allDay.offsite"].tap()
        XCTAssertTrue(app.staticTexts["week.preview.month"].waitForExistence(timeout: 2), "tapping it again clears the selection")
    }

    func testSwitchingWeeks() {
        let app = launch(sample: "fullAccess")
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))

        let grid = app.otherElements["week.grid"].firstMatch
        let thisWeek = app.staticTexts["week.preview.weekNumber"].label
        grid.swipeLeft()
        let today = app.buttons["week.today"]
        XCTAssertTrue(today.waitForExistence(timeout: 2), "swiping left shows the next week")
        XCTAssertNotEqual(app.staticTexts["week.preview.weekNumber"].label, thisWeek, "the bar follows the week")
        XCTAssertEqual(today.value as? String, "Earlier", "from a later week, today lies back")
        XCTAssertFalse(app.buttons["week.event.book-3"].exists, "next week has no sample events")
        attach(app, "Next week")

        today.tap()
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))

        grid.swipeRight()
        XCTAssertTrue(today.waitForExistence(timeout: 2), "swiping right shows the previous week")
        XCTAssertEqual(today.value as? String, "Later", "from an earlier week, today lies ahead")
        attach(app, "Previous week")
        today.tap()
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))

        app.otherElements["week.grid"].firstMatch.swipeLeft()
        XCTAssertTrue(app.buttons["week.today"].waitForExistence(timeout: 2), "swiping left shows the next week")
        app.otherElements["week.grid"].firstMatch.swipeRight()
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2), "swiping right goes back")
    }

    func testHidingACalendar() {
        let app = launch(sample: "fullAccess")
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))

        app.buttons["week.calendars"].tap()
        let friends = app.buttons["calendars.row.friends"]
        XCTAssertTrue(friends.waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["calendars.row.work"].exists)
        XCTAssertTrue(app.staticTexts["GOOGLE"].exists || app.staticTexts["Google"].exists, "grouped by account")
        friends.tap()
        XCTAssertEqual(friends.value as? String, "Hidden")
        XCTAssertTrue(app.buttons["calendars.showAll"].exists)
        attach(app, "Calendars")
        app.buttons["calendars.done"].tap()

        XCTAssertTrue(app.buttons["week.event.dentist-1"].waitForExistence(timeout: 2), "other calendars stay")
        XCTAssertFalse(app.buttons["week.event.book-3"].exists, "Friends events are hidden")
        XCTAssertFalse(app.buttons["week.event.party-4"].exists)
        attach(app, "Week without Friends")

        app.buttons["week.calendars"].tap()
        XCTAssertTrue(app.buttons["calendars.showAll"].waitForExistence(timeout: 2))
        app.buttons["calendars.showAll"].tap()
        app.buttons["calendars.done"].tap()
        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))
    }

    func testAllowAccessShowsEvents() {
        let app = launch(sample: "notDetermined")

        let allow = app.buttons["calendar.allowAccess"]
        XCTAssertTrue(allow.waitForExistence(timeout: 2))
        attach(app, "Not asked yet")
        allow.tap()

        XCTAssertTrue(app.buttons["week.event.book-3"].waitForExistence(timeout: 2))
    }

    func testRefusingAccessShowsSettingsHint() {
        let app = launch(sample: "notDeterminedRefuse")

        app.buttons["calendar.allowAccess"].tap()

        XCTAssertTrue(app.buttons["calendar.openSettings"].waitForExistence(timeout: 2))
    }

    func testDeniedShowsSettingsButton() {
        let app = launch(sample: "denied")

        XCTAssertTrue(app.staticTexts["No Calendar Access"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["calendar.openSettings"].exists)
        attach(app, "Denied")
    }

    func testRestrictedExplainsWhy() {
        let app = launch(sample: "restricted")

        XCTAssertTrue(app.staticTexts["Calendar Access Restricted"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["calendar.allowAccess"].exists)
    }

    func testEmptyWeekShowsTheGrid() {
        let app = launch(sample: "empty")

        XCTAssertTrue(app.otherElements["week.grid"].firstMatch.waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["week.calendars"].exists)
    }

    /// The real EventKit path: the system prompt appears and full access shows the week.
    /// The permission is reset first, so the prompt shows on every run and on any simulator.
    func testRealPermissionPrompt() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        // A prompt left over from an earlier, interrupted run would cover the app: answer it first.
        if alert.waitForExistence(timeout: 1) {
            alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
        }

        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .calendar)
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Calendar"].tap()

        let allow = app.buttons["calendar.allowAccess"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "a fresh permission state asks first")

        // The prompt can take several seconds after a reset, and a tap during the tab switch
        // animation can get lost, so tap again only if the button is still there and free.
        for _ in 0..<2 where !alert.exists {
            if allow.isHittable { allow.tap() }
            _ = alert.waitForExistence(timeout: 15)
        }
        XCTAssertTrue(alert.exists, "the system asks for calendar access")
        attach(springboard, "System prompt")

        // The simulator may run in English or German.
        let allowFull = alert.buttons.matching(NSPredicate(
            format: "label == 'Allow Full Access' OR label == 'Vollen Zugriff erlauben'"
        )).firstMatch
        XCTAssertTrue(allowFull.exists, "the prompt offers full access")
        allowFull.tap()

        XCTAssertTrue(app.buttons["week.calendars"].waitForExistence(timeout: 5), "with full access the tab shows the week")
        attach(app, "Real calendars")
    }

    /// Fails if `element` is not fully inside the screen (the week must fit without scrolling).
    private func assertOnScreen(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(element.frame), "\(element.frame) is outside \(screen)", file: file, line: line)
    }

    /// Whether any element shows `text`, also inside combined labels such as "Calendar, Friends".
    private func hasText(_ text: String, in app: XCUIElement) -> Bool {
        if app.label.contains(text) { return true }
        return app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
