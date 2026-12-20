#if targetEnvironment(simulator)
import XCTest

final class PocketIconUITests: XCTestCase {
    private let app = XCUIApplication()
    private let icons = [
        ("primary", "Dolphin"), ("tide", "Tide"),
        ("classicLight", "Classic Light"), ("classicDark", "Classic Dark"),
        ("clearLight", "Clear · Light"), ("clearDark", "Clear · Dark"),
    ]

    private func button(_ id: String) -> XCUIElement {
        app.buttons["app-icon-\(id)"]
    }

    private func openPicker(_ appearance: String, largeText: Bool = false) {
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance, "-AppleLanguages", "(en)"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        for link in [app.tabBars.buttons["Settings"], app.buttons["settings-personalization"]] {
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            link.tap()
        }
        XCTAssertTrue(app.buttons["Dolphin Gallery"].waitForExistence(timeout: 5))
        reveal(button("primary"))
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<6 where !element.isHittable {
            if element.exists, element.frame.midY < app.windows.firstMatch.frame.midY {
                app.swipeDown(velocity: .slow)
            } else {
                app.swipeUp(velocity: .slow)
            }
        }
        XCTAssertTrue(element.isHittable)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Pocket icons - \(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testBothThemesAndAccessibleSelection() {
        for appearance in ["light", "dark"] {
            openPicker(appearance)
            let primary = button("primary")
            let tide = button("tide")
            XCTAssertTrue(tide.isHittable)
            XCTAssertEqual(primary.frame.midY, tide.frame.midY, accuracy: 2)
            XCTAssertLessThanOrEqual(primary.frame.maxX, tide.frame.minX)
            attach(appearance)
            for (id, title) in icons {
                let icon = button(id)
                reveal(icon)
                XCTAssertEqual(icon.label, "\(title) app icon")
                XCTAssertGreaterThanOrEqual(icon.frame.width, 44)
                XCTAssertGreaterThanOrEqual(icon.frame.height, 44)
            }
            XCTAssertEqual(icons.filter { button($0.0).isSelected }.count, 1)
            attach("\(appearance) - classic")
            app.terminate()
        }
    }

    func testLargeTypeOffersSingleColumn() {
        openPicker("light", largeText: true)
        let primary = button("primary")
        let tide = button("tide")
        XCTAssertGreaterThanOrEqual(tide.frame.minY, primary.frame.maxY)
        XCTAssertGreaterThan(primary.frame.width, app.windows.firstMatch.frame.width * 0.65)
        attach("AX XXXL")
    }

    func testSystemIconRoundTripRestoresOriginal() throws {
        openPicker("dark")
        if app.staticTexts["app-icon-unsupported"].exists {
            XCTAssertFalse(button("tide").isEnabled)
            throw XCTSkip("UIApplication.supportsAlternateIcons is false on this simulator")
        }
        let selected = icons.filter { button($0.0).isSelected }
        XCTAssertEqual(selected.count, 1)
        guard selected.count == 1, let original = selected.first?.0 else { return }

        // Exercise the real Settings buttons; no launch argument overrides the icon.
        defer {
            if !button(original).isSelected { select(original) }
            XCTAssertTrue(button(original).isSelected)
        }
        if original != "primary" { select("primary") }
        select("tide")
        XCTAssertFalse(button("primary").isSelected)
        attach("Tide selected")
        captureHomeScreen("Tide")
        select("primary")
        XCTAssertFalse(button("tide").isSelected)
        captureHomeScreen("Dolphin")
    }

    private func captureHomeScreen(_ name: String) {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        _ = springboard.wait(for: .runningForeground, timeout: 4)
        let icon = springboard.icons["TumoCompanion"].firstMatch
        if springboard.searchFields["App Library"].exists { springboard.swipeRight() }
        if !icon.waitForExistence(timeout: 2) { springboard.swipeLeft() }
        XCTAssertTrue(icon.waitForExistence(timeout: 4))
        XCTAssertTrue(icon.isHittable)
        attach("SpringBoard \(name)")
        app.activate()
        XCTAssertTrue(button("primary").waitForExistence(timeout: 4))
    }

    private func select(_ id: String) {
        let icon = button(id)
        reveal(icon)
        icon.tap()
        // UIKit may display a single acknowledgment, depending on the runtime.
        for owner in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let alert = owner.alerts.firstMatch
            if alert.waitForExistence(timeout: 1), alert.buttons.count == 1,
               alert.buttons["OK"].exists {
                alert.buttons["OK"].tap()
                break
            }
        }
        let selected = NSPredicate(format: "selected == true AND enabled == true")
        let confirmation = XCTNSPredicateExpectation(predicate: selected, object: icon)
        let result = XCTWaiter.wait(for: [confirmation], timeout: 5)
        let error = app.staticTexts["app-icon-error"]
        XCTAssertFalse(error.exists, error.exists ? error.label : "")
        XCTAssertEqual(result, .completed, "iOS did not confirm \(id)")
    }
}
#endif
