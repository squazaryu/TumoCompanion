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

    private func dismissInitialNotificationRequest() {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = system.alerts.firstMatch
        guard alert.waitForExistence(timeout: 1.5) else { return }
        let title = NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "TumoCompanion", "notifications")
        guard title.evaluate(with: alert) || alert.staticTexts.matching(title).firstMatch.exists else { return }
        let deny = alert.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Don’t Allow", "Don't Allow")
        ).firstMatch
        if deny.exists {
            deny.tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        }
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
        dismissInitialNotificationRequest()
        let preview = app.buttons["Open Flipper screen"]
        let initial = preview.frame
        capturePage("Dashboard \(appearance) \(size) \(landscape ? "wide" : "portrait")")
        if landscape { XCTAssertGreaterThan(app.frame.width, app.frame.height) }
        assertDashboardGeometry(app, landscape: landscape)
        app.swipeUp()
        XCTAssertEqual(preview.frame.minY, initial.minY, accuracy: 1)
    }

    private func assertDashboardGeometry(_ app: XCUIApplication, landscape: Bool = false) {
        XCTAssertEqual(app.scrollViews.count, 0, "Home should not be scrollable")
        let tabBar = app.tabBars.firstMatch.frame
        let bounds = app.frame
        let shortcuts = ["Open Field Services", "Open Field Reports", "Open Field Kit",
                         "Open WiFi Survey", "Open AI Radar", "Open Spectrum"]
        let sources = ["updates-source-firmware", "updates-source-packages",
                       "updates-source-community", "updates-source-esp32"]
        let actions = ["Open Flipper screen", "Info", "Open Files", "Open Apps", "Open Backup",
                       "Tools", "updates-open-center"] + shortcuts + sources
        var frames = [String: CGRect]()
        for name in actions {
            let button = app.buttons[name]
            guard button.exists else { return XCTFail("Missing \(name)") }
            let frame = button.frame
            if !button.isHittable {
                let hierarchy = XCTAttachment(string: app.debugDescription)
                hierarchy.name = "Home hit targets \(name)"
                hierarchy.lifetime = .keepAlways
                add(hierarchy)
            }
            XCTAssertTrue(button.isHittable, name)
            XCTAssertTrue(bounds.contains(frame), "\(name) \(frame)")
            XCTAssertLessThanOrEqual(frame.maxY, tabBar.minY - 2, "\(name) \(frame) vs tab bar \(tabBar)")
            // AX may subtract single-precision bounds (e.g. 43.999985 for a
            // 44 pt row on iPhone 17). Allow only coordinate rounding noise.
            let tolerance = CGFloat(Float(max(bounds.height, bounds.width)).ulp) * 2
            XCTAssertGreaterThanOrEqual(frame.height + tolerance, 44, name)
            XCTAssertGreaterThanOrEqual(frame.width + tolerance, 44, name)
            for (otherName, other) in frames {
                XCTAssertFalse(frame.insetBy(dx: 0.5, dy: 0.5).intersects(other),
                               "\(name) \(frame) overlaps \(otherName) \(other)")
            }
            frames[name] = frame
        }

        let tools = frames["Tools"]!
        let updates = frames["updates-open-center"]!
        let preview = frames["Open Flipper screen"]!
        let grid = sources.map { frames[$0]! }
        let columns = abs(grid[0].midY - grid[1].midY) < 1 ? 2 : 1
        for index in grid.indices {
            let tile = grid[index]
            XCTAssertGreaterThanOrEqual(tile.minY, updates.maxY - 0.5)
            XCTAssertLessThanOrEqual(tile.maxY, tools.minY + 0.5)
            if index >= columns {
                let above = grid[index - columns]
                XCTAssertLessThanOrEqual(above.maxY, tile.minY + 0.5)
                XCTAssertEqual(above.midX, tile.midX, accuracy: 1)
            }
            if index % columns != 0 {
                XCTAssertLessThanOrEqual(grid[index - 1].maxX, tile.minX + 0.5)
                XCTAssertEqual(grid[index - 1].midY, tile.midY, accuracy: 1)
            }
        }
        if landscape {
            XCTAssertLessThanOrEqual(preview.maxX, grid[0].minX)
            XCTAssertEqual(tools.midX, grid[0].union(grid[1]).midX, accuracy: 2)
        } else {
            XCTAssertLessThanOrEqual(preview.maxY, updates.minY)
        }
        for name in shortcuts {
            let frame = frames[name]!
            XCTAssertGreaterThanOrEqual(frame.minY, preview.maxY, name)
            if landscape {
                XCTAssertLessThanOrEqual(frame.maxX, grid[0].minX, name)
            } else {
                XCTAssertGreaterThanOrEqual(frame.minY, grid.last!.maxY, name)
                XCTAssertLessThanOrEqual(frame.maxY, tools.minY, name)
            }
        }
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
        for appearance in ["light", "dark"] {
            assertConnectedDashboard(appearance: appearance)
        }
    }

    func testConnectedLongNameFitsAboveConsoleActionsInLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-live-deck-connected-qa", "-pocket-long-name-qa"]
        app.launch()
        let name = app.staticTexts["home-device-name"]
        guard name.waitForExistence(timeout: 5) else { return XCTFail("Missing name") }
        dismissInitialNotificationRequest()
        capturePage("Classic Home - long device name - landscape")
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        XCTAssertEqual(name.label, "Flipper TUMOFLIP WORKSHOP")
        let controls = app.otherElements["console-right-controls"].frame
        XCTAssertTrue(controls.insetBy(dx: -1, dy: -1).contains(name.frame))
        XCTAssertGreaterThan(name.frame.minX, app.buttons["Open Flipper screen"].frame.maxX)
        XCTAssertLessThanOrEqual(name.frame.maxY, app.buttons["Info"].frame.minY)
        XCTAssertLessThanOrEqual(controls.maxY, app.staticTexts["connection-status-title"].frame.minY)
        XCTAssertLessThanOrEqual(controls.maxX, app.buttons["updates-source-firmware"].frame.minX)
        assertDashboardGeometry(app, landscape: true)
    }

    private func assertConnectedDashboard(appearance: String) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-onboardingDone", "YES",
            "-appearanceMode", appearance,
            "-live-deck-connected-qa",
        ]
        app.launch()
        defer { app.terminate() }
        let title = app.staticTexts["home-device-name"]
        guard title.waitForExistence(timeout: 5) else { return XCTFail("Missing device name") }
        dismissInitialNotificationRequest()
        capturePage("Classic Home 1.13.6 - connected QA - \(appearance)")
        XCTAssertEqual(title.label, "Flipper TUMOFLIP")
        let status = app.staticTexts["connection-status-title"]
        XCTAssertEqual(status.label, "Ready")
        XCTAssertTrue(app.staticTexts["FLIPPER CONSOLE"].exists)
        let preview = app.buttons["Open Flipper screen"].frame
        XCTAssertGreaterThan(title.frame.minX, preview.maxX)
        XCTAssertLessThanOrEqual(title.frame.maxY, app.buttons["Info"].frame.minY)
        let channelLabel = app.staticTexts["console-channel"]
        XCTAssertEqual(channelLabel.label, "BLE")
        let channel = channelLabel.frame
        let bridge = app.staticTexts["Bridge v2"].frame
        let battery = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Battery 79 percent")
        ).firstMatch.frame
        XCTAssertLessThanOrEqual(status.frame.maxX, battery.minX)
        XCTAssertLessThanOrEqual(battery.maxX, channel.minX)
        XCTAssertLessThanOrEqual(channel.maxX, bridge.minX)
        let center = app.buttons["updates-open-center"]
        XCTAssertEqual(center.label, "Open updates center")
        for item in [status.frame, battery, channel, bridge] {
            XCTAssertGreaterThanOrEqual(item.minY, preview.maxY - 0.5)
            XCTAssertLessThanOrEqual(item.maxY, center.frame.minY + 0.5)
            XCTAssertEqual(item.midY, bridge.midY, accuracy: 2)
        }
        XCTAssertFalse(app.buttons["Ready"].exists)
        XCTAssertFalse(app.staticTexts["Connected & ready"].exists)
        XCTAssertFalse(app.staticTexts["Bridge v1"].exists)
        XCTAssertFalse(app.staticTexts["LIVE"].exists)

        assertDashboardGeometry(app)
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

        let title = app.staticTexts["home-device-name"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Flipper TUMOFLIP")
        XCTAssertTrue(app.navigationBars["Home"].exists)
        let initialTitle = title.frame
        let source = app.buttons["updates-source-community"]
        XCTAssertTrue(source.isHittable)
        let initialFrame = source.frame
        capturePage("\(screenshotPrefix) - initial")

        // Start inside a real source tile, even if Dynamic Type changes its position.
        let start = source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: -48))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.navigationBars["Home"].exists)
        XCTAssertEqual(title.frame, initialTitle)
        XCTAssertTrue(source.isHittable)
        XCTAssertEqual(source.frame, initialFrame, "A drag must not move the source or open it")
        XCTAssertFalse(app.navigationBars["Community apps"].exists)
        capturePage("\(screenshotPrefix) - after short drag")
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
