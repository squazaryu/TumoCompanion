import XCTest

final class LiveDeckHomeUITests: XCTestCase {
    func testSettingsAndDisconnectedBackupAreReachableInBothThemes() {
        for style in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", style]
            app.launch()
            let settings = app.tabBars.buttons["Settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
            let ids = ["personalization", "home-dashboard", "flipper-desktop",
                       "connectivity", "automation", "developer", "about"]
            for id in ids {
                let row = app.buttons["settings-\(id)"]
                guard row.waitForExistence(timeout: 3) else { return XCTFail("Missing \(id)") }
                XCTAssertGreaterThanOrEqual(row.frame.height, 44)
            }
            capturePage("Settings \(style)")
            app.tabBars.buttons["Home"].tap()
            app.buttons["Open Backup"].tap()
            XCTAssertTrue(app.navigationBars["Backup & Restore"].waitForExistence(timeout: 4))
            XCTAssertTrue(app.staticTexts["Connect to see folders."].exists)
            XCTAssertFalse(app.staticTexts["Loading folders…"].exists)
            XCTAssertFalse(app.buttons["Back up now"].isEnabled)
            capturePage("Backup offline \(style)")
            app.terminate()
        }
    }

    private func capturePage(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDashboardFitsWithoutScrollingInLightMode() {
        assertDashboardFits(appearance: "light")
    }

    func testDashboardFitsWithoutScrollingWithLargeType() {
        assertDashboardFits(appearance: "dark", size: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    func testDashboardFitsWithoutScrollingInLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        assertDashboardFits(appearance: "dark", landscape: true)
    }

    private func assertDashboardFits(appearance: String, size: String = "UICTContentSizeCategoryL",
                                     landscape: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance,
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        let tools = app.buttons["Tools"]
        guard tools.waitForExistence(timeout: 6) else { return XCTFail("No tools button") }
        let preview = app.buttons["Open Flipper screen"]
        let initial = preview.frame
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Dashboard \(appearance) \(size) \(landscape ? "wide" : "portrait")"
        shot.lifetime = .keepAlways
        add(shot)
        if landscape { XCTAssertGreaterThan(app.frame.width, app.frame.height) }
        XCTAssertEqual(app.scrollViews.count, 0, "Home should not be scrollable")
        let tabBar = app.tabBars.firstMatch.frame
        XCTAssertLessThanOrEqual(tools.frame.maxY, tabBar.minY - 2, "Tools must sit above the floating tab bar: \(tools.frame) vs \(tabBar)")
        let actions = ["Open Flipper screen", "Info", "Open Files", "Open Apps", "Open Backup",
                       "updates-open-center", "updates-source-firmware", "updates-source-packages",
                       "updates-source-community", "updates-source-esp32", "Open Field Services",
                       "Open Field Reports", "Open Field Kit", "Open WiFi Survey", "Open AI Radar",
                       "Open Spectrum", "Tools"]
        let buttons = actions.map { app.buttons[$0] }
        var frames = [CGRect]()
        for (name, button) in zip(actions, buttons) {
            guard button.exists else { XCTFail("Missing \(name)"); continue }
            let frame = button.frame
            XCTAssertTrue(button.isHittable, name)
            XCTAssertTrue(app.frame.contains(frame), "\(name) \(frame)")
            XCTAssertGreaterThanOrEqual(frame.height, 44, name)
            XCTAssertGreaterThanOrEqual(frame.width, 44, name)
            for other in frames {
                XCTAssertFalse(frame.insetBy(dx: 0.5, dy: 0.5).intersects(other), "\(name) \(frame) overlaps \(other)")
            }
            frames.append(frame)
        }
        app.swipeUp()
        XCTAssertEqual(preview.frame.minY, initial.minY, accuracy: 1)
    }

    func testHomeSourceListRendersInDarkMode() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-onboardingDone", "YES",
            "-appearanceMode", "dark",
        ]
        app.launch()

        XCTAssertTrue(app.buttons["updates-source-esp32"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Tools"].exists)
        XCTAssertFalse(app.buttons["Open ESP32"].exists)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Live Deck home - dark"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testHomeShowsIndependentLiveDeckSurfaces() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light"]
        app.launch()

        XCTAssertTrue(app.staticTexts["FLIPPER CONSOLE"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SOURCES"].exists)
        XCTAssertTrue(app.buttons["updates-open-center"].exists)
        XCTAssertTrue(app.buttons["updates-source-firmware"].exists)
        XCTAssertTrue(app.buttons["updates-source-packages"].exists)
        XCTAssertTrue(app.buttons["updates-source-community"].exists)
        XCTAssertTrue(app.buttons["updates-source-esp32"].exists)
        XCTAssertTrue(app.buttons["Info"].exists)
        XCTAssertTrue(app.buttons["Open Files"].exists)
        XCTAssertTrue(app.buttons["Open Apps"].exists)
        XCTAssertTrue(app.buttons["Open Backup"].exists)
        XCTAssertFalse(app.buttons["Open Remotes"].exists)
        XCTAssertTrue(app.buttons["Open Field Services"].exists)
        XCTAssertTrue(app.staticTexts["QUICK ACCESS"].exists)
        XCTAssertFalse(app.staticTexts["6/6"].exists)
        XCTAssertTrue(app.buttons["Tools"].exists)

        let closedScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        closedScreenshot.name = "Live Deck home - closed"
        closedScreenshot.lifetime = .keepAlways
        add(closedScreenshot)

        app.buttons["Tools"].tap()
        XCTAssertFalse(app.buttons["Open ESP32"].exists)
        let remaining = ["Open Relay", "Open TumoNet", "Open Remotes", "Open Media Remote"]
        XCTAssertTrue(app.staticTexts["\(remaining.count) available"].waitForExistence(timeout: 3))
        for label in remaining { XCTAssertTrue(app.buttons[label].isHittable, label) }
        XCTAssertTrue(app.buttons["Open Remotes"].exists)
        XCTAssertFalse(app.staticTexts["CURRENT ACTIVITY"].exists)
        XCTAssertFalse(app.staticTexts["Tap screen to open remote"].exists)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Live Deck home - tools open"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Close tools"].tap()
        XCTAssertTrue(app.buttons["Tools"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Open Remotes"].exists)
    }

    func testFirmwareSourceStaysOnDemandUntilOpened() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light"]
        app.launch()

        let firmware = app.buttons["updates-source-firmware"]
        XCTAssertTrue(firmware.waitForExistence(timeout: 5))
        XCTAssertTrue(firmware.label.contains("On demand"))

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Home Firmware source on demand"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        firmware.tap()
        XCTAssertTrue(app.navigationBars["Firmware"].waitForExistence(timeout: 3))
    }

    func testSourceRowsRouteToDedicatedUpdateScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light"]

        app.launch()
        XCTAssertTrue(app.buttons["updates-source-firmware"].waitForExistence(timeout: 5))
        app.buttons["updates-source-firmware"].tap()
        XCTAssertTrue(app.navigationBars["Firmware"].waitForExistence(timeout: 3))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["updates-source-packages"].waitForExistence(timeout: 5))
        app.buttons["updates-source-packages"].tap()
        XCTAssertTrue(app.navigationBars["Firmware packages"].waitForExistence(timeout: 3))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["updates-source-community"].waitForExistence(timeout: 5))
        app.buttons["updates-source-community"].tap()
        XCTAssertTrue(app.navigationBars["Community apps"].waitForExistence(timeout: 3))
        capturePage("Community toolbar from Home")
        app.buttons["More Community apps actions"].tap()
        let help = app.buttons["Community apps help"]
        XCTAssertTrue(help.waitForExistence(timeout: 3))
        help.tap()
        XCTAssertTrue(app.navigationBars["Community apps help"].waitForExistence(timeout: 3))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["updates-source-esp32"].waitForExistence(timeout: 5))
        app.buttons["updates-source-esp32"].tap()
        XCTAssertTrue(app.navigationBars["ESP32 Firmware"].waitForExistence(timeout: 3))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["updates-open-center"].waitForExistence(timeout: 5))
        app.buttons["updates-open-center"].tap()
        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 3))
        let community = app.buttons["updates-center-source-community"]
        let esp32 = app.buttons["updates-center-source-esp32"]
        let firmware = app.buttons["updates-center-source-firmware"]
        XCTAssertTrue(community.waitForExistence(timeout: 3))
        XCTAssertTrue(esp32.waitForExistence(timeout: 3))
        XCTAssertTrue(firmware.label.contains("On demand"))
        XCTAssertGreaterThan(esp32.frame.minY, community.frame.maxY)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Updates center with ESP32 source - light"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        esp32.tap()
        XCTAssertTrue(app.navigationBars["ESP32 Firmware"].waitForExistence(timeout: 3))
    }

    func testUpdatesCenterIncludesESP32SourceInDarkMode() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "dark"]
        app.launch()

        XCTAssertTrue(app.buttons["updates-open-center"].waitForExistence(timeout: 5))
        app.buttons["updates-open-center"].tap()
        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 3))

        let community = app.buttons["updates-center-source-community"]
        let esp32 = app.buttons["updates-center-source-esp32"]
        XCTAssertTrue(community.waitForExistence(timeout: 3))
        XCTAssertTrue(esp32.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(esp32.frame.minY, community.frame.maxY)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Updates center with ESP32 source - dark"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testConnectedConsoleUsesCompactStatusRail() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-onboardingDone", "YES",
            "-appearanceMode", "light",
            "-live-deck-connected-qa",
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["FLIPPER CONSOLE"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Flipper TUMOFLIP"].exists)
        XCTAssertTrue(app.staticTexts["Ready"].exists)
        XCTAssertTrue(app.staticTexts["BLE"].exists)
        XCTAssertTrue(app.staticTexts["Bridge v2"].exists)
        XCTAssertFalse(app.buttons["Ready"].exists)
        XCTAssertFalse(app.staticTexts["Connected & ready"].exists)
        XCTAssertFalse(app.staticTexts["Bridge v1"].exists)
        XCTAssertFalse(app.staticTexts["LIVE"].exists)

        let tools = app.buttons["Tools"]
        XCTAssertTrue(tools.exists)
        XCTAssertGreaterThan(tools.frame.minY, 0)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Live Deck home - connected compact console"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testHomeKeepsNavigationChromeStableAfterSmallScroll() {
        assertNavigationChromeStaysStable(
            appearance: "light",
            screenshotPrefix: "Live Deck home - light navigation"
        )
    }

    func testHomeKeepsNavigationChromeStableAfterSmallScrollInDarkMode() {
        assertNavigationChromeStaysStable(
            appearance: "dark",
            screenshotPrefix: "Live Deck home - dark navigation"
        )
    }

    private func assertNavigationChromeStaysStable(
        appearance: String,
        screenshotPrefix: String
    ) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-onboardingDone", "YES",
            "-appearanceMode", appearance,
            "-live-deck-connected-qa",
        ]
        app.launch()

        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["FLIPPER CONSOLE"].exists)
        let source = app.buttons["updates-source-community"]
        let initialFrame = source.frame

        let initialScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        initialScreenshot.name = "\(screenshotPrefix) - initial"
        initialScreenshot.lifetime = .keepAlways
        add(initialScreenshot)

        let screen = app.windows.firstMatch
        let start = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.58))
        let end = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.50))
        start.press(forDuration: 0.1, thenDragTo: end)

        XCTAssertTrue(app.navigationBars["Home"].exists)
        XCTAssertTrue(app.staticTexts["FLIPPER CONSOLE"].exists)
        XCTAssertEqual(source.frame, initialFrame, "A drag must not move the source or open it")

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(screenshotPrefix) - after short drag"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testHomeLayoutSettingsMatchCurrentDashboard() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light"]
        app.launch()

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()

        let homeLayout = app.buttons["settings-home-dashboard"]
        XCTAssertTrue(homeLayout.waitForExistence(timeout: 5))
        homeLayout.tap()

        XCTAssertTrue(app.staticTexts["Flipper Console"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Quick Access"].exists)
        XCTAssertFalse(app.staticTexts["Revision"].exists)
        XCTAssertFalse(app.staticTexts["Tools Quick Access"].exists)

        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Drawer"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Add ESP32"].exists)
        XCTAssertFalse(app.staticTexts["Add (tool.title)"].exists)
        XCTAssertTrue(app.staticTexts["More Tools"].exists)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Home layout current settings"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testBuildVersionLivesInAboutInsteadOfHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light"]
        app.launch()

        XCTAssertFalse(app.staticTexts["Ready for field work"].exists)
        XCTAssertFalse(app.staticTexts["about-app-version"].exists)

        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()

        let about = app.buttons["settings-about"]
        XCTAssertTrue(about.waitForExistence(timeout: 5))
        about.tap()

        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Version"].exists)
        XCTAssertTrue(app.staticTexts["about-app-version"].exists)

        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "About with app version"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
