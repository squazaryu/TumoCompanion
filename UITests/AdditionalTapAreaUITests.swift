import XCTest

extension XCTestCase {
    func captureTapResult(_ title: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Tap area - " + title
        shot.lifetime = .keepAlways
        add(shot)
    }
}

final class AdditionalTapAreaUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("Synthetic touch tests only")
        #endif
    }

    func testMeasurementGapOpensPicker() {
        let app = launch("-field-reports-qa")
        let session = app.buttons["field-report-open-sensors_123_0.csv"]
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        session.tap()
        let menu = app.buttons["field-measurement-picker"]
        tapAcrossRow(menu, at: 0.60, in: app)
        XCTAssertTrue(app.buttons["Humidity %"].firstMatch.waitForExistence(timeout: 4))
        captureTapResult("Measurement choices")
    }

    func testProtectionFieldNeverInvokesItsAddButton() {
        let app = launch("-protected-apps-audit-qa")
        let field = app.textFields["protection-name"]
        let add = app.buttons["protection-add"]
        for _ in 0..<8 where !field.isHittable { app.swipeUp() }
        XCTAssertTrue(field.isHittable && add.exists)
        XCTAssertFalse(add.isEnabled)
        XCTAssertLessThanOrEqual(field.frame.maxX, add.frame.minX)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        app.typeText("test")
        XCTAssertTrue(add.isEnabled)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(field.value as? String, "test")
        XCTAssertTrue(add.isEnabled)
        captureTapResult("Protection draft")
    }

    func testCollectionLabelOpensMenu() {
        let app = openGallery()
        let menu = app.buttons["gallery-collection-picker"]
        tapAcrossRow(menu, at: 0.24, in: app)
        let item = app.buttons.matching(NSPredicate(format: "label == %@", "All animations")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 4))
        XCTAssertNotEqual(item.identifier, "gallery-collection-picker")
    }

    func testDurationGapOpensEditor() {
        let app = openGallery()
        let timing = app.segmentedControls["dolphin-timing-picker"]
        XCTAssertTrue(timing.waitForExistence(timeout: 5))
        timing.buttons["Custom"].tap()
        tapAcrossRow(app.buttons["dolphin-duration-link"], at: 0.51, in: app)
        XCTAssertTrue(app.navigationBars["Animation duration"].waitForExistence(timeout: 4))
    }

    func testCollectionNamePaddedEdgeFocusesUnsavedDraft() {
        let app = openGallery()
        let add = app.buttons["New collection"]
        for _ in 0..<8 where !add.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(add.isHittable)
        add.tap()
        let name = app.textFields["gallery-collection-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.isHittable)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: app.frame.width * 0.79, dy: name.frame.minY - app.frame.minY + 6
        )).tap()
        app.typeText("123")
        XCTAssertEqual(name.value as? String, "123")
        XCTAssertTrue(app.navigationBars["Collection"].exists)
    }

    func testPackageFileLabelChangesSelectionWithoutExpandingAnotherRow() {
        let app = launch("-fw-packages-action-bar-qa")
        let drawer = app.buttons["fw-packages-details-drawer-toggle"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 5))
        drawer.tap()
        let group = app.buttons["fw-packages-expand-module_one"]
        XCTAssertTrue(group.waitForExistence(timeout: 4))
        group.tap()
        let file = app.switches["fw-packages-file-module_one-tumoflip_xremote.fap"]
        XCTAssertTrue(file.waitForExistence(timeout: 4))
        XCTAssertTrue(file.isEnabled)
        let initial = file.value as? String
        XCTAssertNotNil(initial)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.5)).tap()
        XCTAssertNotEqual(file.value as? String, initial)
        XCTAssertEqual(group.value as? String, "Expanded")
    }

    private func launch(_ fixture: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tap-areas-qa", "-onboardingDone", "YES", "-AppleLanguages", "(en)"]
        if let fixture { app.launchArguments.append(fixture) }
        app.launch()
        return app
    }

    private func openGallery() -> XCUIApplication {
        let app = launch()
        for item in [app.tabBars.buttons["Settings"], app.buttons["settings-personalization"],
                     app.buttons["Dolphin Gallery"]] {
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            item.tap()
        }
        return app
    }

    private func tapAcrossRow(_ item: XCUIElement, at fraction: CGFloat, in app: XCUIApplication) {
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        for _ in 0..<4 where !item.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(item.isHittable)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: app.frame.width * fraction, dy: item.frame.midY - app.frame.minY
        )).tap()
    }
}
