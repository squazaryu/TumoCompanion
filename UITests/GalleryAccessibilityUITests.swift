import XCTest

final class GalleryAccessibilityUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = [
            "-onboardingDone", "YES",
            "-AppleLanguages", "(en)",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        for button in [app.tabBars.buttons["Settings"], app.buttons["settings-personalization"],
                       app.buttons["Dolphin Gallery"]] {
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
    }

    func testBuiltInLibraryUsesFullWidthAtAccessibilitySize() {
        expandLegacy(screenshotName: "Legacy library header - AX XXXL")
        let artwork = app.otherElements["dolphin-preview-L1_Tv_128x47"]
        assertFullWidth(artwork, screenshotName: "Legacy library - AX XXXL")
        XCTAssertEqual(artwork.label, "Tv")
    }

    func testUnsavedEditorUsesFullWidthAtAccessibilitySize() {
        let editor = app.buttons["New collection"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        XCTAssertTrue(app.textFields["Collection name"].waitForExistence(timeout: 5))
        expandLegacy(screenshotName: "Unsaved collection header - AX XXXL")
        let tile = app.buttons["Tv"]
        assertFullWidth(tile, screenshotName: "Unsaved collection - AX XXXL")
        XCTAssertEqual(tile.value as? String, "Not selected")
    }

    private func expandLegacy(screenshotName: String) {
        let legacy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Legacy'")).firstMatch
        XCTAssertTrue(legacy.waitForExistence(timeout: 5))
        legacy.tap()
        attachScreenshot(screenshotName)
    }

    private func attachScreenshot(_ screenshotName: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = screenshotName
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertFullWidth(_ tile: XCUIElement, screenshotName: String) {
        for _ in 0..<4 where !tile.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        attachScreenshot(screenshotName)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(tile.frame.width, window.width * 0.65)
        XCTAssertEqual(tile.frame.midX, window.midX, accuracy: 2)
    }
}
