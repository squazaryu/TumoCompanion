import XCTest

final class CatalogTapAreaUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testCommunityRowWhitespaceChangesSelection() {
        let app = launch("-community-release-picker-qa")
        let result = app.staticTexts["community-release-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Auto")

        // Use window width, not a potentially text-sized accessibility frame.
        for choice in ["fixture-1", "fixture-2", "Auto"] {
            let row = app.buttons["community-release-\(choice.lowercased())"]
            XCTAssertTrue(row.waitForExistence(timeout: 3))
            XCTAssertTrue(row.isHittable)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: app.frame.width * 0.68, dy: row.frame.midY - app.frame.minY)).tap()
            let changed = expectation(for: NSPredicate(format: "label == %@", choice), evaluatedWith: result)
            wait(for: [changed], timeout: 3)
        }
    }

    func testUnavailableCommunityRowWhitespaceKeepsAuto() {
        let app = launch("-community-release-picker-qa")
        let result = app.staticTexts["community-release-result"]
        let row = app.buttons["community-release-unavailable"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Auto")
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        XCTAssertFalse(row.isEnabled)
        XCTAssertTrue(app.frame.contains(row.frame))

        // Tap the screen directly: the disabled button must not be activated by XCTest.
        let point = CGVector(dx: row.frame.midX - app.frame.minX, dy: row.frame.midY - app.frame.minY)
        app.coordinate(withNormalizedOffset: .zero).withOffset(point).tap()
        let changed = expectation(for: NSPredicate(format: "label != %@", "Auto"), evaluatedWith: result)
        changed.isInverted = true
        wait(for: [changed], timeout: 0.5)
        XCTAssertEqual(result.label, "Auto")
    }

    func testCommunityRowTrailingEdgeWithAccessibilityType() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-tap-areas-qa", "-onboardingDone", "YES", "-AppleLanguages", "(en)", "-community-release-picker-qa",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ]
        app.launch()
        let result = app.staticTexts["community-release-result"]
        let row = app.buttons["community-release-fixture-1"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Auto")
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        XCTAssertTrue(row.isHittable)
        XCTAssertGreaterThan(row.frame.width, app.frame.width * 0.75)
        row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -5, dy: 0)).tap()
        let selected = expectation(for: NSPredicate(format: "label == %@", "fixture-1"), evaluatedWith: result)
        wait(for: [selected], timeout: 3)
    }

    func testPackageCheckboxAndDisclosureEdgesActIndependently() {
        let app = launch("-fw-packages-action-bar-qa")
        let drawer = app.buttons["fw-packages-details-drawer-toggle"]
        XCTAssertTrue(drawer.waitForExistence(timeout: 5))
        drawer.tap()
        let selection = app.buttons["fw-packages-select-base"]
        let disclosure = app.buttons["fw-packages-expand-base"]
        for button in [selection, disclosure] {
            XCTAssertTrue(button.waitForExistence(timeout: 3))
            XCTAssertTrue(button.isHittable)
            XCTAssertTrue(button.isEnabled)
        }
        XCTAssertEqual(selection.value as? String, "1 of 1 selected")
        XCTAssertEqual(disclosure.value as? String, "Collapsed")

        selection.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(selection.value as? String, "0 of 1 selected")
        XCTAssertEqual(disclosure.value as? String, "Collapsed")

        disclosure.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        XCTAssertEqual(disclosure.value as? String, "Expanded")
        XCTAssertEqual(selection.value as? String, "0 of 1 selected")
    }

    private func launch(_ fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tap-areas-qa", "-onboardingDone", "YES", "-AppleLanguages", "(en)", fixture]
        app.launch()
        return app
    }
}
