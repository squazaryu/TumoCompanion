import XCTest

/// Inspect only in-memory fixtures. Never invoke the transaction buttons.
final class UpdateDensityUITests: XCTestCase {
    func testCommunityReviewAndCleanupHaveSeparateTargets() {
        let app = launch(["-community-route-cleanup-qa", "ready"], appearance: "light")
        checkPair(app.buttons["community-cleanup-action"], app.buttons["community-cleanup-recheck"], in: app)
        XCTAssertTrue(app.buttons["Community apps history"].exists)
        XCTAssertTrue(app.buttons["More Community apps actions"].exists)
    }

    func testCommunityShowsAnIdenticalReviewReasonOnlyOnce() {
        let app = launch(["-community-route-cleanup-qa", "review"], appearance: "dark", largeType: true)
        let drawer = app.buttons["community-apps-details-drawer-toggle"]
        guard drawer.waitForExistence(timeout: 6) else { return XCTFail("Missing community drawer") }
        drawer.tap()
        let review = app.descendants(matching: .any).matching(identifier: "community-cleanup-review-count").firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["community-cleanup-kept"].exists)
        XCTAssertTrue(app.staticTexts["community-cleanup-removed"].exists)
        let reason = "Install the current app at its new path first."
        let lines = app.staticTexts.matching(NSPredicate(format: "label == %@", reason))
        XCTAssertEqual(lines.count, 1, "The current review must not repeat a visible Last Run entry")
        XCTAssertFalse(app.buttons["community-cleanup-action"].exists)
    }

    func testPackageInstallAndCleanupHaveSeparateTargets() {
        let app = launch(["-fw-packages-action-bar-qa"], appearance: "dark")
        checkPair(app.buttons["fw-packages-install-action"], app.buttons["fw-packages-cleanup-action"], in: app)
        let actions = app.buttons["fw-packages-install-action"].frame
        let drawer = app.buttons["fw-packages-details-drawer-toggle"].frame
        XCTAssertGreaterThanOrEqual(drawer.minY - actions.maxY, 4)
        XCTAssertLessThanOrEqual(drawer.minY - actions.maxY, 32, "The action bar must sit next to the folder tab")
        app.buttons["fw-packages-cleanup-action"].tap()
        let cancel = app.buttons["Cancel FW Packages cleanup"]
        let confirm = app.buttons["Confirm FW Packages cleanup"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["fw-packages-install-action"].exists)
        checkPair(cancel, confirm, in: app)
        XCTAssertLessThanOrEqual(confirm.frame.maxY, drawer.minY)
        cancel.tap()
        XCTAssertTrue(app.buttons["fw-packages-install-action"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["fw-packages-cleanup-action"].isHittable)
    }

    func testPackageGroupSelectionAndExpansionAreDistinct() {
        let app = launch(["-fw-packages-action-bar-qa"], appearance: "light")
        let drawer = app.buttons["fw-packages-details-drawer-toggle"]
        guard drawer.waitForExistence(timeout: 6) else { return XCTFail("Missing package drawer") }
        drawer.tap()
        let selection = app.buttons["fw-packages-select-base"]
        let expansion = app.buttons["fw-packages-expand-base"]
        checkPair(selection, expansion, in: app)
        XCTAssertTrue(selection.label.contains("Base"))
        XCTAssertTrue(expansion.label.contains("Base"))
        XCTAssertNotEqual(selection.label, expansion.label)
        XCTAssertEqual(expansion.value as? String, "Collapsed")
    }

    func testFirmwareDetailsAndPrepareHaveSeparateTargetsWithLargeType() {
        let app = launch(["-firmware-release-labels-qa", "dev"], appearance: "light", largeType: true)
        let drawer = app.buttons["firmware-releases-drawer-toggle"]
        guard drawer.waitForExistence(timeout: 6) else { return XCTFail("Missing firmware drawer") }
        drawer.tap()
        XCTAssertTrue(app.staticTexts["Dev 012-001"].waitForExistence(timeout: 4))
        let details = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Details for ")).firstMatch
        let prepare = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Prepare ")).firstMatch
        checkPair(details, prepare, in: app)
    }

    private func launch(_ arguments: [String], appearance: String, largeType: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance] + arguments
        if largeType {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        let deny = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")
        ).firstMatch
        if deny.waitForExistence(timeout: 2) { deny.tap() }
        return app
    }

    private func checkPair(_ first: XCUIElement, _ second: XCUIElement, in app: XCUIApplication) {
        guard first.waitForExistence(timeout: 6), second.waitForExistence(timeout: 4) else {
            return XCTFail("Both actions must remain available in the fixture")
        }
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(first.label) and \(second.label)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        for button in [first, second] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, button.label)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, button.label)
            XCTAssertGreaterThanOrEqual(button.frame.minX, app.frame.minX, button.label)
            XCTAssertLessThanOrEqual(button.frame.maxX, app.frame.maxX, button.label)
        }
        let overlap = first.frame.intersection(second.frame)
        XCTAssertTrue(overlap.isEmpty, "Actions must not share a hit area: \(overlap)")
    }
}
