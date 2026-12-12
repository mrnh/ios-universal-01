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
        // The finished workout groups equal sets: six done sets of 3 @ 112 kg
        XCTAssertTrue(app.staticTexts["6×3 @ 112 kg"].waitForExistence(timeout: 2))
    }

    func testLoggingAWorkout() {
        let app = launch(sample: true)
        XCTAssertTrue(app.buttons["training.nextUp"].waitForExistence(timeout: 2))
        app.buttons["training.nextUp"].tap()
        XCTAssertTrue(app.navigationBars["Session 2.2"].waitForExistence(timeout: 2))

        // The bar at the bottom shows bench press, set 5 (four are ticked), and ticks it
        let bar = app.staticTexts["training.bar.set"]
        XCTAssertTrue(bar.waitForExistence(timeout: 2))
        XCTAssertEqual(bar.label, "4 @ 80 kg")
        app.buttons["training.bar.tick"].tap()
        XCTAssertTrue(app.buttons["training.set.bench.4"].label.hasSuffix("done"), app.buttons["training.set.bench.4"].label)

        // A set toggle unticks it again
        app.buttons["training.set.bench.4"].tap()
        XCTAssertFalse(app.buttons["training.set.bench.4"].label.hasSuffix("done"))

        // The rest timer runs and pauses
        app.buttons["training.timer.start"].tap()
        XCTAssertTrue(app.staticTexts["training.timer.left"].waitForExistence(timeout: 2))
        app.buttons["training.timer.pause"].tap()
        XCTAssertTrue(app.buttons["training.timer.resume"].waitForExistence(timeout: 2))
        app.buttons["training.timer.reset"].tap()
        XCTAssertTrue(app.buttons["training.timer.start"].waitForExistence(timeout: 2))

        // Tapping a dimmed exercise brings it into focus
        let dips = app.descendants(matching: .any)["training.card.+dips"]
        if !dips.isHittable { app.swipeUp() }
        dips.tap()
        XCTAssertTrue(app.buttons["training.set.+dips.0"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["training.set.+dips.0"].isEnabled)
        attach(app, "Workout")

        app.buttons["training.session.finish"].tap()
        // The dialog's action can show up twice in the tree (the sheet and its presentation layer)
        let confirm = app.buttons["training.session.finishConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        confirm.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Finished'")).firstMatch.waitForExistence(timeout: 2))
    }

    func testHistory() {
        let app = launch(sample: true)
        let history = app.buttons["training.history"]
        XCTAssertTrue(history.waitForExistence(timeout: 2))
        history.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 2))

        let workout = app.buttons["training.history.0:w1s1"]
        if !workout.isHittable { app.swipeUp() }
        XCTAssertTrue(workout.waitForExistence(timeout: 2))
        workout.tap()
        XCTAssertTrue(app.navigationBars["Session 1.1"].waitForExistence(timeout: 2))
        app.buttons["training.workout.edit"].tap()
        let done = app.buttons["Set 1 done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 2))
        XCTAssertTrue(done.isSelected)
        done.tap()
        XCTAssertFalse(app.buttons["Set 1 done"].firstMatch.isSelected, "unticked while correcting")
        app.buttons["training.workout.edit"].tap()
        XCTAssertTrue(app.staticTexts["Squat"].exists || app.buttons["Squat"].exists)
        attach(app, "Finished workout")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        // Back in the history, still scrolled down to the workout: the exercises are at the top
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 2))
        app.swipeDown()
        let squat = app.buttons["Squat"].firstMatch
        XCTAssertTrue(squat.waitForExistence(timeout: 2))
        squat.tap()
        XCTAssertTrue(app.navigationBars["Squat"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Personal Bests"].exists || app.staticTexts["PERSONAL BESTS"].exists)
        attach(app, "Exercise history")
    }

    func testSettings() {
        let app = launch(sample: true)
        let settings = app.buttons["training.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 2))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Training Settings"].waitForExistence(timeout: 2))
        // LabeledContent reads out as one element ("Squat, 140 kg → 147 kg"), its text may sit in the label or the value
        let squatLift = app.descendants(matching: .any).matching(NSPredicate(
            format: "(label CONTAINS '140' AND label CONTAINS '147') OR (value CONTAINS '140' AND value CONTAINS '147')")).firstMatch
        XCTAssertTrue(squatLift.exists, "squat 1RM and the re-test goal")
        XCTAssertFalse(app.buttons["training.settings.editLifts"].exists, "fixed once the cycle has started")
        attach(app, "Settings")

        app.buttons["training.settings.groups"].tap()
        XCTAssertTrue(app.navigationBars["Accessory Work"].waitForExistence(timeout: 2))
        // A row reads out as "Overhead Press, 3×8 @ 40 kg · rest 1:30"
        func row(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch
        }
        XCTAssertTrue(row("Overhead Press").exists)
        app.buttons["training.groups.add.A"].tap()
        let pick = app.buttons["Tuck-Ups"]
        XCTAssertTrue(pick.waitForExistence(timeout: 2))
        pick.tap()
        XCTAssertTrue(row("Tuck-Ups").waitForExistence(timeout: 2), "added to group A")
        attach(app, "Accessory work")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let abort = app.buttons["training.settings.abort"]
        if !abort.isHittable { app.swipeUp() }
        abort.tap()
        let confirm = app.buttons["Abort Cycle"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        app.sheets.buttons["Abort Cycle"].exists ? app.sheets.buttons["Abort Cycle"].tap() : app.buttons.matching(identifier: "Abort Cycle").element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Aborted'")).firstMatch.waitForExistence(timeout: 2))
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
