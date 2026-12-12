import XCTest

/// The Training tab: starting a first cycle, and a cycle in progress (`-training-sample`).
@MainActor
final class TrainingUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(sample: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + (sample ? ["-training-sample"] : [])
        app.launch()
        let tab = app.tabBars.buttons["Training"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        return app
    }

    func testStartingAFirstCycle() {
        let app = launch(sample: false)

        XCTAssertTrue(app.navigationBars["New Training Cycle"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["training.setup.import"].exists, "a first start offers the import")
        app.buttons["training.program.wendler-531"].tap()
        XCTAssertTrue(app.buttons["training.program.wendler-531"].isSelected)
        app.buttons["training.setup.next"].tap()

        XCTAssertTrue(app.navigationBars["5/3/1"].waitForExistence(timeout: 2))
        app.buttons["training.details.start"].tap()
        XCTAssertEqual(app.staticTexts["training.details.error"].label, "Enter a 1RM for each main lift.")

        for (index, value) in ["60", "180", "100", "140"].enumerated() {
            let field = app.textFields["training.details.rm.\(index)"]
            if !field.isHittable { app.swipeUp() }
            field.tap()
            field.typeText(value)
        }
        // The TM text joins the field's "1RM" label: "1RM, TM 54 kg"
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "TM 54 kg")).firstMatch.exists,
                      "the training max next to the 1RM")
        app.buttons["training.details.start"].tap()

        XCTAssertTrue(app.navigationBars["5/3/1"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["training.nextUp"].exists)
        XCTAssertTrue(app.buttons["training.nextUp"].label.contains("Session 1.1"), app.buttons["training.nextUp"].label)
        XCTAssertTrue(app.buttons["training.nextUp"].label.contains("Overhead Press 5 / 5 / 5+ @ 35.1 / 40.5 / 45.9 kg"),
                      "planned weights rounded up to 0.1 kg: \(app.buttons["training.nextUp"].label)")
    }

    func testCycleInProgress() {
        let app = launch(sample: true)

        XCTAssertTrue(app.navigationBars["Russian Masters Program"].waitForExistence(timeout: 2))
        let open = app.buttons["training.nextUp"]
        XCTAssertTrue(open.exists)
        XCTAssertTrue(open.label.contains("Session 2.2"))
        open.tap()

        XCTAssertTrue(app.navigationBars["Session 2.2"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Bench Press"].exists)
        XCTAssertTrue(app.staticTexts["6×4 @ 80 kg"].exists)
        XCTAssertTrue(app.staticTexts["Dips"].exists, "accessory work of group B")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let finished = app.buttons["training.session.w1s1"]
        if !finished.isHittable { app.swipeDown() }
        XCTAssertTrue(finished.waitForExistence(timeout: 2))
        // The status is the row's accessibility value
        XCTAssertEqual(finished.value as? String, "Done", finished.label)
        finished.tap()
        XCTAssertTrue(app.navigationBars["Session 1.1"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["112 × 3 ✓ · 112 × 3 ✓ · 112 × 3 ✓ · 112 × 3 ✓ · 112 × 3 ✓ · 112 × 3 ✓"].exists)
    }
}
