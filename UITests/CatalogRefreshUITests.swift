import XCTest

final class CatalogRefreshUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testCommunityAutoRefreshesWithoutRelaunchOrManualReleaseSelection() {
        check("community", old: "29nov2026", new: "2dec2026")
    }

    func testFirmwareRefreshesItsFreshCatalogWithoutChangingChannel() {
        check("firmware", old: "t-flppr-fw-011", new: "t-flppr-fw-012")
    }

    func testPackagesRefreshesItsLatestCompatibleRevision() {
        check("packages", old: "Stable 008", new: "Stable 009", contains: true)
    }

    private func check(_ mode: String, old: String, new: String, contains: Bool = false) {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance,
                                   "-catalog-refresh-qa", mode]
            addUIInterruptionMonitor(withDescription: "Known notification permission") { alert in
                let deny = alert.buttons.matching(NSPredicate(
                    format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
                guard deny.exists else { return false }
                deny.tap()
                return true
            }
            app.launch()
            let prior = text(old, in: app, contains: contains)
            XCTAssertTrue(prior.waitForExistence(timeout: 12))
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let deny = springboard.alerts.buttons.matching(NSPredicate(
                format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
            if deny.waitForExistence(timeout: 2) { deny.tap() }
            let scroll = app.scrollViews.firstMatch
            XCTAssertTrue(scroll.waitForExistence(timeout: 3))
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo:
                    scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
            XCTAssertTrue(text(new, in: app, contains: contains).waitForExistence(timeout: 12))
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "Fresh \(mode) catalog - \(appearance)"
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    private func text(_ value: String, in app: XCUIApplication, contains: Bool) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: contains ? "label CONTAINS %@" : "label == %@", value))
            .firstMatch
    }
}
