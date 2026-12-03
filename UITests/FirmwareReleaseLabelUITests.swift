import XCTest

final class FirmwareReleaseLabelUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testSingleBuildKeepsItsChannelAndDevIterationInBothThemes() {
        for appearance in ["light", "dark"] {
            for (mode, label) in [("dev", "Dev 012-001"), ("stable", "Stable 012")] {
                let app = launch(mode, appearance)
                app.buttons["firmware-releases-drawer-toggle"].tap()
                XCTAssertTrue(app.staticTexts[label].waitForExistence(timeout: 5))
                XCTAssertFalse(app.staticTexts["Version 012"].exists)
                XCTAssertTrue(app.staticTexts.matching(identifier: "t-flppr-fw-012").firstMatch.exists,
                              "The installed identity must remain separate from a catalog label")
                attach("Firmware single \(mode) - \(appearance)")
                app.terminate()
            }
        }
    }

    func testGroupedAndLegacyDevBuildsKeepTheirFullIdentityInBothThemes() {
        for appearance in ["light", "dark"] {
            for (mode, line) in [("multiple", "012"), ("legacy", "089-040")] {
                let app = launch(mode, appearance)
                app.buttons["firmware-releases-drawer-toggle"].tap()
                XCTAssertTrue(app.staticTexts["Dev \(line)"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.staticTexts["Dev \(line)-002"].exists)
                XCTAssertTrue(app.staticTexts["Dev \(line)-001"].exists)
                XCTAssertFalse(app.staticTexts["Beta 001"].exists)
                attach("Firmware grouped \(mode) - \(appearance)")
                app.terminate()
            }
        }
    }

    private func launch(_ mode: String, _ appearance: String) -> XCUIApplication {
        addUIInterruptionMonitor(withDescription: "Known notification permission") { alert in
            let deny = alert.buttons.matching(NSPredicate(
                format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
            guard deny.exists else { return false }
            deny.tap()
            return true
        }
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance,
                               "-firmware-release-labels-qa", mode]
        app.launch()
        XCTAssertTrue(app.buttons["firmware-releases-drawer-toggle"].waitForExistence(timeout: 5))
        let deny = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")).firstMatch
        if deny.waitForExistence(timeout: 2) { deny.tap() }
        return app
    }

    private func attach(_ title: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
    }
}
