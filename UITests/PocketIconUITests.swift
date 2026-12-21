#if targetEnvironment(simulator)
import UIKit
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

    private func openPicker(_ appearance: String, largeText: Bool = false, staleRead: Bool = false) {
        app.launchArguments = ["-onboardingDone", "YES", "-appearanceMode", appearance, "-AppleLanguages", "(en)"]
        if staleRead { app.launchArguments.append("-icon-stale-primary-qa") }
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

    func testStaleNameAcrossRelaunchStillChangesSpringBoard() throws {
        // Only the read is simulated: both choices go through the real system API.
        openPicker("light", staleRead: true)
        XCTAssertTrue(button("tide").isEnabled)
        select("tide")
        let lag = app.staticTexts["app-icon-readback-lag"]
        XCTAssertTrue(lag.waitForExistence(timeout: 5))
        let tide = try iconPixels(captureHomeScreen("Tide with stale readback"))
        app.terminate()
        openPicker("light", staleRead: true)
        XCTAssertTrue(button("tide").isSelected)
        XCTAssertTrue(lag.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["app-icon-error"].exists)
        select("primary")
        XCTAssertTrue(lag.waitForNonExistence(timeout: 5))
        let dolphin = try iconPixels(captureHomeScreen("Dolphin after stale readback"))
        let changed = zip(tide, dolphin).filter { abs(Int($0) - Int($1)) > 48 }
        XCTAssertGreaterThan(changed.count, tide.count / 25, "SpringBoard kept the same artwork")
    }

    @discardableResult
    private func captureHomeScreen(_ name: String) -> XCUIScreenshot {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        _ = springboard.wait(for: .runningForeground, timeout: 4)
        let icon = springboard.icons["TumoCompanion"].firstMatch
        if springboard.searchFields["App Library"].exists { springboard.swipeRight() }
        if !icon.waitForExistence(timeout: 2) { springboard.swipeLeft() }
        XCTAssertTrue(icon.waitForExistence(timeout: 4))
        XCTAssertTrue(icon.isHittable)
        let image = icon.screenshot()
        attach("SpringBoard \(name)")
        app.activate()
        XCTAssertTrue(button("primary").waitForExistence(timeout: 4))
        return image
    }

    // The icon AX element can include the caption. Sample only its central
    // artwork, omitting the label, badge and rounded corners.
    private func iconPixels(_ shot: XCUIScreenshot) throws -> [UInt8] {
        let image = try XCTUnwrap(shot.image.cgImage)
        let size = 32
        let context = try XCTUnwrap(CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return (9..<27).flatMap { y in (9..<23).map { x in data[y * size + x] } }
    }

    private func select(_ id: String) {
        let icon = button(id)
        reveal(icon)
        icon.tap()
        // The system prompt can arrive after UIKit starts the change. Check both
        // owners until the prompt appears, or UIKit finishes without a prompt.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let message = NSPredicate(
            format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "changed the icon", "TumoCompanion"
        )
        let prompts = [springboard, app].map { $0.alerts.containing(message).firstMatch }
        let error = app.staticTexts["app-icon-error"]
        let response = NSPredicate { _, _ in
            prompts.contains { $0.exists } || (icon.isSelected && icon.isEnabled) || error.exists
        }
        let ready = XCTNSPredicateExpectation(predicate: response, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 15) == .completed else {
            attach("No response for \(id)")
            return XCTFail("Timed out waiting for the TumoCompanion icon change: \(id)")
        }
        if let alert = prompts.first(where: { $0.exists }) {
            let ok = alert.buttons["OK"]
            guard alert.buttons.count == 1, ok.waitForExistence(timeout: 3) else {
                return XCTFail("Unexpected TumoCompanion icon confirmation")
            }
            ok.tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        }
        let selected = NSPredicate(format: "selected == true AND enabled == true")
        let confirmation = XCTNSPredicateExpectation(predicate: selected, object: icon)
        let result = XCTWaiter.wait(for: [confirmation], timeout: 10)
        XCTAssertFalse(error.exists, error.exists ? error.label : "")
        XCTAssertEqual(result, .completed, "iOS did not confirm \(id)")
    }
}
#endif
