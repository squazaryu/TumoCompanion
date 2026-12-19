import XCTest

final class FlipperPanelUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testNativePreviewAndSeparateSavesInLightAndDark() {
        for appearance in ["light", "dark"] {
            let app = launch(appearance)
            let open = app.buttons["panel-open"]
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            open.tap()
            XCTAssertTrue(app.staticTexts["Editor open on Flipper"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.images["panel-native-preview"].exists)
            shot("Panel editor \(appearance)")
            let add = app.buttons["Add Time"]
            reveal(add, app)
            let storageLabel = app.staticTexts["panel-page-title-2"]
            XCTAssertTrue(storageLabel.exists)
            XCTAssertEqual(storageLabel.label, "SD card")
            XCTAssertGreaterThan(storageLabel.frame.width, 32)
            shot("Panel page names \(appearance)")
            add.tap()
            let save = app.buttons["panel-save-layout"]
            reveal(save, app)
            XCTAssertTrue(save.isEnabled)
            save.tap()
            XCTAssertTrue(app.staticTexts["Synthetic writes: 1"].waitForExistence(timeout: 5))
            let interval = app.buttons["panel-cycle-picker"]
            reveal(interval, app)
            interval.tap()
            app.buttons["15 seconds"].firstMatch.tap()
            let saveCycle = app.buttons["panel-save-cycle"]
            reveal(saveCycle, app)
            XCTAssertTrue(saveCycle.isEnabled)
            saveCycle.tap()
            XCTAssertTrue(app.staticTexts["Synthetic writes: 2"].waitForExistence(timeout: 5))
            shot("Verified panel settings \(appearance)")
            app.terminate()
        }
    }

    func testLargeTextAndUnconfirmedSaveBlocksReplay() {
        let app = launch("dark", extra: ["-panel-editor-large-qa", "-panel-editor-failure-qa"])
        let open = app.buttons["panel-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        let add = app.buttons["Add Time"]
        reveal(add, app)
        add.tap()
        let save = app.buttons["panel-save-layout"]
        reveal(save, app)
        save.tap()
        XCTAssertTrue(app.staticTexts["Synthetic writes: 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        shot("Unconfirmed panel save large text")
        app.terminate()
    }

    private func launch(_ appearance: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-panel-editor-qa"]
            + (appearance == "light" ? ["-panel-editor-light-qa"] : []) + extra
        app.launch()
        return app
    }
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }
    private func shot(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
