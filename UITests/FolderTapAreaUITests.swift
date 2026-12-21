import XCTest

final class FolderTapAreaUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-tap-areas-qa", "-folder-tap-qa", "-AppleLanguages", "(en)"]
        app.launch()
        XCTAssertTrue(app.staticTexts["folder-tap-counts"].waitForExistence(timeout: 5))
        expectCounts("A:0 B:0 All:0 Clear:0")
    }

    func testSpacerSelectsOnlyFirstFolderOnce() {
        let row = app.cells.containing(.button, identifier: "folder-a").firstMatch
        XCTAssertTrue(row.isHittable)
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).tap()
        expectCounts("A:1 B:0 All:0 Clear:0")
    }

    func testTopEdgeSelectsOnlySecondFolderOnce() {
        let row = app.cells.containing(.button, identifier: "folder-b").firstMatch
        XCTAssertTrue(row.isHittable)
        row.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: row.frame.width * 0.75, dy: 6)).tap()
        expectCounts("A:0 B:1 All:0 Clear:0")
        captureTapResult("Second folder only")
    }

    func testAllAndClearHaveSeparateTargets() {
        let all = app.buttons["Select all items"]
        let clear = app.buttons["Clear selection"]
        XCTAssertTrue(all.isHittable && clear.isHittable)
        for button in [all, clear] {
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertLessThan(all.frame.maxX, clear.frame.minX)
        all.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0))
            .withOffset(CGVector(dx: -5, dy: 5)).tap()
        expectCounts("A:0 B:0 All:1 Clear:0")
        clear.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 1))
            .withOffset(CGVector(dx: 5, dy: -5)).tap()
        expectCounts("A:0 B:0 All:1 Clear:1")
        XCTAssertFalse(clear.isEnabled)

        // Tap the screen position, not the disabled accessibility element.
        let origin = app.frame.origin
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: clear.frame.midX - origin.x, dy: clear.frame.midY - origin.y))
            .tap()
        all.tap()
        expectCounts("A:0 B:0 All:2 Clear:1")
        XCTAssertTrue(clear.isEnabled)
    }

    private func expectCounts(_ expected: String) {
        let counts = app.staticTexts["folder-tap-counts"]
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", expected), object: counts)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 2), .completed,
                       "Expected \(expected), observed \(counts.label)")
    }
}
