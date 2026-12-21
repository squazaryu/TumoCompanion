import XCTest

final class ServiceTapAreaUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("Local fixture only")
        #endif
    }

    func testToggleGapChangesValueExactlyOnce() {
        let app = launch()
        let toggle = app.switches["field-services-webhook"]
        tap(toggle, trailingInset: 104, in: app)
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertEqual(app.staticTexts["service-tap-state"].label, "Changes: 1, fields: 0/0")
    }

    func testSwitchAndLeadingLabelEachChangeValueExactlyOnce() {
        let app = launch()
        let toggle = app.switches["field-services-webhook"]
        let state = app.staticTexts["service-tap-state"]
        tap(toggle, trailingInset: 56, in: app)
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertEqual(state.label, "Changes: 1, fields: 0/0")
        tap(toggle, trailingInset: app.frame.width - 56, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertEqual(state.label, "Changes: 2, fields: 0/0")
    }

    func testDisabledControlsDoNotToggleOrFocus() {
        let app = launch(disabled: true)
        let toggle = app.switches["field-services-webhook"]
        let field = app.textFields["field-services-webhook-url"]
        XCTAssertFalse(toggle.isEnabled)
        XCTAssertFalse(field.isEnabled)
        for control in [toggle, field] {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: app.frame.width * 0.60, dy: control.frame.midY - app.frame.minY
            )).tap()
        }
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertEqual(app.staticTexts["service-tap-state"].label, "Changes: 0, fields: 0/0")
    }

    func testEmptyFieldTrailingEdgesFocusOnlyTheTappedField() {
        let app = launch()
        let state = app.staticTexts["service-tap-state"]
        // Type via the application so XCTest cannot refocus the intended field.
        tap(app.textFields["field-services-webhook-url"], trailingInset: 48, in: app)
        app.typeText("123")
        XCTAssertEqual(state.label, "Changes: 0, fields: 3/0")
        tap(app.secureTextFields["field-services-webhook-token"], trailingInset: 48, in: app)
        app.typeText("456")
        XCTAssertEqual(state.label, "Changes: 0, fields: 3/3")
        captureTapResult("URL and secure field")
    }

    func testFieldsHaveMinimumHeightAndAcceptTopEdgeTaps() {
        checkFieldEdges(fromTop: true)
    }

    func testFieldsHaveMinimumHeightAndAcceptBottomEdgeTaps() {
        checkFieldEdges(fromTop: false)
    }

    private func checkFieldEdges(fromTop: Bool) {
        let app = launch()
        let state = app.staticTexts["service-tap-state"]
        let url = app.textFields["field-services-webhook-url"]
        let secret = app.secureTextFields["field-services-webhook-token"]
        for (field, counts) in [(url, "3/0"), (secret, "3/3")] {
            XCTAssertTrue(field.isHittable)
            let frame = field.frame
            // XCTest derives height from two fractional screen coordinates.
            XCTAssertGreaterThanOrEqual(frame.height + 2 * app.frame.height.ulp, 44, field.identifier)
            let y = fromTop ? frame.minY + 6 : frame.maxY - 6
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: frame.midX - app.frame.minX, dy: y - app.frame.minY
            )).tap()
            app.typeText("123")
            XCTAssertEqual(state.label, "Changes: 0, fields: \(counts)")
        }
    }

    private func launch(disabled: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tap-areas-qa", "-onboardingDone", "YES", "-service-tap-qa"]
        if disabled { app.launchArguments.append("-tap-controls-disabled") }
        app.launch()
        let state = app.staticTexts["service-tap-state"]
        XCTAssertTrue(state.waitForExistence(timeout: 5))
        XCTAssertEqual(state.label, "Changes: 0, fields: 0/0")
        return app
    }

    private func tap(_ row: XCUIElement, trailingInset: CGFloat, in app: XCUIApplication) {
        XCTAssertTrue(row.isHittable)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: app.frame.width - trailingInset, dy: row.frame.midY - app.frame.minY
        )).tap()
    }
}
