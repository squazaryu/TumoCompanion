import XCTest

final class SettingsTapAreaUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("Settings hit-area checks require a simulator.")
        #endif
    }

    func testAboutTrailingSpaceShowsIntroduction() {
        let app = openSettings("about", title: "About")
        tapRow(app.buttons["Show intro again"], in: app)
        let skip = app.buttons["Skip introduction"]
        XCTAssertTrue(skip.waitForExistence(timeout: 4))
        skip.tap()
        XCTAssertTrue(skip.waitForNonExistence(timeout: 4))
    }

    func testConnectivityTrailingSpaceOpensFieldServices() {
        let app = openSettings("connectivity", title: "Connectivity")
        tapRow(app.buttons["field-services-settings-link"], in: app)
        XCTAssertTrue(app.navigationBars["Field Services"].waitForExistence(timeout: 4))
        captureTapResult("Field Services opened")
    }

    func testForgetRowOnlyOffersConfirmationAndCanBeCancelled() {
        let app = openSettings("connectivity", title: "Connectivity")
        tapRow(app.buttons["ble-forget-saved-flipper"], in: app)
        let alert = app.alerts["Forget saved Flipper?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 4))
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.navigationBars["Connectivity"].exists)
    }

    func testPreviewGapChangesOnlyPreviewWhileStartupIsDisabled() {
        let app = launch(extra: ["-panel-editor-qa"])
        let writes = app.staticTexts["panel-qa-writes"]
        XCTAssertTrue(writes.waitForExistence(timeout: 5))
        let preview = app.buttons["panel-preview-picker"]
        tapRow(preview, in: app, x: app.frame.width * 0.5)
        let option = app.buttons["SD card"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 4))
        option.tap()
        XCTAssertEqual(preview.value as? String, "SD card")

        let start = app.buttons["panel-start-picker"]
        for _ in 0..<6 where !start.exists { app.swipeUp() }
        XCTAssertTrue(start.exists)
        XCTAssertFalse(start.isEnabled)
        XCTAssertEqual(start.value as? String, "Status")
        XCTAssertEqual(writes.label, "Synthetic writes: 0")
    }

    func testIntervalPickerGapOpensMenuWithoutSaving() {
        let app = launch(extra: ["-panel-editor-qa"])
        let writes = app.staticTexts["panel-qa-writes"]
        XCTAssertTrue(writes.waitForExistence(timeout: 5))
        XCTAssertEqual(writes.label, "Synthetic writes: 0")
        let open = app.buttons["panel-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 4))
        open.tap()
        XCTAssertTrue(app.staticTexts["Editor open on Flipper"].waitForExistence(timeout: 4))
        let start = app.buttons["panel-start-picker"]
        for _ in 0..<6 where !start.exists { app.swipeUp() }
        XCTAssertTrue(start.exists && start.isEnabled)
        // Between the leading title and the trailing "Off" value.
        tapRow(app.buttons["panel-cycle-picker"], in: app, x: app.frame.width * 0.62)
        let option = app.buttons["15 seconds"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 4))
        captureTapResult("Interval choices")
        option.tap()
        XCTAssertTrue(app.buttons["panel-save-cycle"].isEnabled)
        XCTAssertEqual(writes.label, "Synthetic writes: 0")
    }

    private func openSettings(_ category: String, title: String) -> XCUIApplication {
        let app = launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 4))
        tapRow(app.buttons["settings-\(category)"], in: app)
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 4))
        return app
    }

    private func tapRow(_ row: XCUIElement, in app: XCUIApplication, x: CGFloat? = nil) {
        for _ in 0..<6 {
            if row.exists && row.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(row.exists && row.isHittable && row.isEnabled)
        // Only y comes from the control: a text-sized label must not move x inward.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: x ?? (app.frame.width - 48), dy: row.frame.midY - app.frame.minY
        )).tap()
    }

    private func launch(extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tap-areas-qa", "-onboardingDone", "YES", "-deviceServices.locationEnabled.v1", "NO"] + extra
        app.launch()
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 2) {
            let title = NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@",
                                    "TumoCompanion", "notifications")
            guard title.evaluate(with: alert) || alert.staticTexts.matching(title).firstMatch.exists else {
                XCTFail("Unexpected system prompt; left untouched")
                return app
            }
            let deny = NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")
            alert.buttons.matching(deny).firstMatch.tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 4))
        }
        return app
    }
}
