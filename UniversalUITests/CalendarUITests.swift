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
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 2))
        return app
    }

    func testListsNextThreeEventsAndOpensDetails() {
        let app = launch(sample: "fullAccess")

        XCTAssertTrue(app.buttons["calendar.event.0"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["calendar.event.2"].exists)
        XCTAssertFalse(app.buttons["calendar.event.3"].exists, "only three events are listed")
        XCTAssertTrue(app.staticTexts["Team Offsite"].exists)
        XCTAssertTrue(app.staticTexts["Book Club"].exists)
        XCTAssertFalse(app.staticTexts["Flight to Lisbon"].exists)
        attach(app, "Events")

        app.buttons["calendar.event.2"].tap()
        XCTAssertTrue(app.staticTexts["calendar.detail.title"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.staticTexts["calendar.detail.title"].label, "Book Club")
        XCTAssertTrue(hasText("Friends", in: app), "calendar name")
        XCTAssertTrue(hasText("Chapter 4 to 7.", in: app), "notes")
        XCTAssertTrue(hasText("Alex", in: app), "organizer")
        attach(app, "Details")
    }

    func testAllowAccessShowsEvents() {
        let app = launch(sample: "notDetermined")

        let allow = app.buttons["calendar.allowAccess"]
        XCTAssertTrue(allow.waitForExistence(timeout: 2))
        attach(app, "Not asked yet")
        allow.tap()

        XCTAssertTrue(app.buttons["calendar.event.0"].waitForExistence(timeout: 2))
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

    func testNoEvents() {
        let app = launch(sample: "empty")

        XCTAssertTrue(app.staticTexts["No Upcoming Events"].waitForExistence(timeout: 2))
    }

    /// The real EventKit path: the system prompt appears and full access lists the simulator's events.
    /// The simulator's calendar permission for the app should be reset before the run.
    func testRealPermissionPrompt() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Calendar"].tap()

        let allow = app.buttons["calendar.allowAccess"]
        if allow.waitForExistence(timeout: 2) {
            allow.tap()
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let alert = springboard.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "the system asks for calendar access")
            attach(springboard, "System prompt")
            // The simulator may run in English or German.
            let allowFull = alert.buttons.matching(NSPredicate(
                format: "label == 'Allow Full Access' OR label == 'Vollen Zugriff erlauben'"
            )).firstMatch
            XCTAssertTrue(allowFull.exists, "the prompt offers full access")
            allowFull.tap()
        }

        let listed = app.buttons["calendar.event.0"]
        let shown = listed.waitForExistence(timeout: 5) || app.staticTexts["No Upcoming Events"].exists
        XCTAssertTrue(shown, "with full access the tab shows events or the empty state")
        attach(app, "Real calendars")
    }

    /// Whether any element shows `text`, also inside combined labels such as "Calendar, Friends".
    private func hasText(_ text: String, in app: XCUIApplication) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
