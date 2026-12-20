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
            XCTAssertGreaterThanOrEqual(frame.height, 44, name)
            XCTAssertGreaterThanOrEqual(frame.width, 44, name)
            for (otherName, other) in frames {
                XCTAssertFalse(frame.insetBy(dx: 0.5, dy: 0.5).intersects(other),
                               "\(name) \(frame) overlaps \(otherName) \(other)")
            }
            frames[name] = frame
        }

        let quickAccess = app.staticTexts["Quick Access"].frame
        let tools = frames["Tools"]!
        let updates = frames["updates-open-center"]!
        XCTAssertTrue(bounds.contains(quickAccess))
        XCTAssertLessThanOrEqual(quickAccess.maxX, tools.minX)
        XCTAssertEqual(quickAccess.midY, tools.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(frames["Open Flipper screen"]!.maxY, tools.minY + 0.5)
        let grid = sources.map { frames[$0]! }
        if landscape { XCTAssertLessThanOrEqual(tools.maxX, grid[0].minX + 0.5) }
        for name in shortcuts {
            let frame = frames[name]!
            XCTAssertGreaterThanOrEqual(frame.minY, tools.maxY - 0.5, name)
            if landscape {
                XCTAssertLessThanOrEqual(frame.maxX, grid[0].minX + 0.5, name)
            } else {
                XCTAssertLessThanOrEqual(frame.maxY, updates.minY + 0.5, name)
            }
        }
        for row in [0, 2] {
            XCTAssertLessThanOrEqual(grid[row].maxX, grid[row + 1].minX + 0.5)
            XCTAssertEqual(grid[row].midY, grid[row + 1].midY, accuracy: 1)
        }
        for column in 0...1 {
            XCTAssertLessThanOrEqual(updates.maxY, grid[column].minY + 0.5)
            XCTAssertLessThanOrEqual(grid[column].maxY, grid[column + 2].minY + 0.5)
            XCTAssertEqual(grid[column].midX, grid[column + 2].midX, accuracy: 1)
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

        XCTAssertTrue(app.staticTexts["home-device-name"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["updates-open-center"].label, "Updates")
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
        XCTAssertTrue(app.staticTexts["Quick Access"].exists)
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
        XCTAssertFalse(app.staticTexts["On demand"].exists)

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

    func testConnectedLongNameLeavesRoomForDeviceMenuInLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", "light",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-live-deck-connected-qa", "-pocket-long-name-qa"]
        app.launch()
        let name = app.staticTexts["home-device-name"]
        guard name.waitForExistence(timeout: 5) else { return XCTFail("Missing name") }
        let status = app.staticTexts["connection-status-title"]
        let options = app.buttons["Connection options"]
        XCTAssertEqual(name.label, "TUMOFLIP WORKSHOP")
        XCTAssertTrue(options.isHittable)
        XCTAssertLessThanOrEqual(name.frame.maxX, status.frame.minX)
        XCTAssertLessThanOrEqual(status.frame.maxX, options.frame.minX)
        XCTAssertLessThanOrEqual(options.frame.maxX, app.buttons["updates-open-center"].frame.minX)
        capturePage("Pocket long device name with menu")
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
        capturePage("Home 1 - connected QA - \(appearance)")
        XCTAssertEqual(title.label, "TUMOFLIP")
        let status = app.staticTexts["connection-status-title"]
        XCTAssertEqual(status.label, "Ready")
        let options = app.buttons["Connection options"]
        XCTAssertTrue(options.isHittable)
        XCTAssertGreaterThanOrEqual(options.frame.width, 44)
        XCTAssertLessThanOrEqual(status.frame.maxX, options.frame.minX)
        let refresh = app.buttons["Refresh connection"]
        XCTAssertTrue(refresh.isHittable)
        XCTAssertGreaterThanOrEqual(refresh.frame.width, 44)
        XCTAssertGreaterThanOrEqual(refresh.frame.height, 44)
        XCTAssertLessThanOrEqual(refresh.frame.maxX, title.frame.minX)
        XCTAssertLessThanOrEqual(title.frame.maxX, status.frame.minX)
        XCTAssertEqual(title.frame.midY, status.frame.midY, accuracy: 2)
        let preview = app.buttons["Open Flipper screen"].frame
        XCTAssertLessThanOrEqual(refresh.frame.maxY, preview.minY + 0.5)
        let channel = app.staticTexts["BLE"].frame
        let bridge = app.staticTexts["Bridge v2"].frame
        let battery = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Battery 79 percent")
        ).firstMatch.frame
        XCTAssertLessThanOrEqual(channel.maxX, bridge.minX)
        XCTAssertLessThanOrEqual(bridge.maxX, battery.minX)
        let tools = app.buttons["Tools"].frame
        for item in [channel, bridge, battery] {
            XCTAssertGreaterThanOrEqual(item.minY, preview.maxY - 0.5)
            XCTAssertLessThanOrEqual(item.maxY, tools.minY + 0.5)
            XCTAssertEqual(item.midY, bridge.midY, accuracy: 2)
        }
        XCTAssertEqual(app.buttons["updates-open-center"].label, "Updates")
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
        XCTAssertEqual(title.label, "TUMOFLIP")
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
