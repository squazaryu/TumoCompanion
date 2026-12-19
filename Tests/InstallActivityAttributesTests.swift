import XCTest
import UnleashedShared

final class InstallActivityAttributesTests: XCTestCase {
    func testIslandAccessibilityReadsProgressOrWaitsWithoutAnnouncingAnOldPercentage() {
        var state = InstallActivityAttributes.ContentState(
            current: 1, total: 4, detail: "Example", phase: .running, stage: .verifying
        )
        XCTAssertEqual(state.islandAccessibilityLabel(title: "Library", isStale: false),
                       "Library, Verifying, 25%")
        XCTAssertEqual(state.islandAccessibilityLabel(title: "Library", isStale: true),
                       "Library, Waiting for TumoCompanion")
        state.total = 0
        XCTAssertEqual(state.islandAccessibilityLabel(title: "Library", isStale: false),
                       "Library, Verifying, Total not available")
    }

    func testIslandAccessibilityDistinguishesTerminalStatesEvenWhenStale() {
        let cases: [(InstallActivityAttributes.ContentState.Phase, String)] = [
            (.succeeded, "Done"), (.completedWithIssues, "Completed with issues"),
            (.failed, "Failed"), (.stopped, "Stopped"),
        ]
        for (phase, spokenResult) in cases {
            let state = InstallActivityAttributes.ContentState(
                current: 1, total: 4, detail: "Example", phase: phase
            )
            for stale in [false, true] {
                XCTAssertEqual(state.islandAccessibilityLabel(title: "Library", isStale: stale),
                               "Library, \(spokenResult)")
            }
        }
    }

    func testProgressNormalizesInvalidCounts() {
        let state = InstallActivityAttributes.ContentState(
            current: -3,
            total: 0,
            detail: "Starting",
            phase: .running
        )

        XCTAssertEqual(state.current, 0)
        XCTAssertEqual(state.total, 0)
        XCTAssertEqual(state.fraction, 0)
        XCTAssertEqual(state.progressText, "…")
    }

    func testProgressCapsAtOneHundredPercent() {
        let state = InstallActivityAttributes.ContentState(
            current: 8,
            total: 4,
            detail: "Done",
            phase: .succeeded
        )

        XCTAssertEqual(state.fraction, 1)
        XCTAssertEqual(state.progressText, "Done")
        XCTAssertEqual(state.compactProgressText, "✓")
    }

    func testPartialFailureHasDistinctTerminalState() {
        let state = InstallActivityAttributes.ContentState(
            current: 3,
            total: 4,
            detail: "One failed",
            phase: .completedWithIssues
        )

        XCTAssertEqual(state.progressText, "Issues")
        XCTAssertEqual(state.compactProgressText, "!")
    }

    func testUnitsAreNeverGuessedAndCompactProgressHasNoLargeCounters() throws {
        let state = InstallActivityAttributes.ContentState(
            current: 2_500, total: 10_000, detail: "plugin.fap", phase: .running,
            unit: .work, stage: .installing
        )
        XCTAssertEqual(state.compactProgressText, "25%")
        XCTAssertNil(state.display.counter)
        let legacy = try JSONDecoder().decode(
            InstallActivityAttributes.ContentState.self,
            from: Data(#"{"current":5000,"total":10000,"detail":"old","phase":"running"}"#.utf8)
        )
        XCTAssertEqual(legacy.compactProgressText, "50%")
        XCTAssertNil(legacy.display.counter)
        XCTAssertEqual(legacy.stageTitle, "Working")
    }

    func testUnknownDownloadDoesNotInventATotalOrPercentage() {
        let state = InstallActivityAttributes.ContentState(
            current: 12_000, total: -1, detail: "pack.zip", phase: .running,
            unit: .bytes, stage: .downloading
        )
        XCTAssertTrue(state.display.isIndeterminate)
        XCTAssertEqual(state.compactProgressText, "…")
        XCTAssertNotNil(state.display.counter)
        XCTAssertFalse(state.display.counter?.contains(" / ") ?? true)
    }
}
