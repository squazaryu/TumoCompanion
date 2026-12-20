import XCTest
import BackgroundTasks
@testable import UnleashedCompanion

final class PluginUpdateMonitorTests: XCTestCase {
    @MainActor
    func testRefreshUsesAnHourlyRequestOffTheMainThread() async {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let submitted = expectation(description: "Background refresh submitted")
        let work = PluginUpdateMonitor.schedule(now: now) { request in
            XCTAssertFalse(Thread.isMainThread)
            XCTAssertEqual(request.identifier, PluginUpdateMonitor.taskID)
            XCTAssertEqual(request.earliestBeginDate, now.addingTimeInterval(3600))
            submitted.fulfill()
        }
        let accepted = await work.value
        XCTAssertTrue(accepted)
        await fulfillment(of: [submitted], timeout: 2)
    }

    func testRefreshSubmissionErrorIsNotSuccess() async {
        let work = PluginUpdateMonitor.schedule { _ in throw URLError(.notConnectedToInternet) }
        let accepted = await work.value
        XCTAssertFalse(accepted)
    }

    func testRefreshWaitsForSubmissionAndStillChecksAfterDenial() async {
        for accepted in [true, false] {
            var events: [String] = []
            let result = await PluginUpdateMonitor.performBackgroundRefresh(
                scheduleNext: {
                    await Task.yield()
                    events.append("submitted")
                    return accepted
                },
                refresh: {
                    events.append("checked")
                    return true
                }
            )
            XCTAssertEqual(events, ["submitted", "checked"])
            XCTAssertEqual(result, accepted)
        }
    }

    func testExpiredBackgroundRefreshDoesNotStartAnotherCheck() async {
        let work = Task {
            await PluginUpdateMonitor.performBackgroundRefresh(
                scheduleNext: {
                    withUnsafeCurrentTask { $0?.cancel() }
                    return true
                },
                refresh: {
                    XCTFail("Expired background task must not start a network check")
                    return true
                }
            )
        }
        let success = await work.value
        XCTAssertFalse(success)
    }

    func testChangedTagIsStoredOnlyAfterNotificationSucceeds() async throws {
        let suite = "PluginUpdateMonitorTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = UpdateReleaseSource(
            repo: "owner/repo",
            lastTagKey: "lastTag",
            title: "Title",
            body: { $0 }
        )
        defaults.set("v1", forKey: source.lastTagKey)

        let failed = await PluginUpdateMonitor.check(
            defaults: defaults,
            sources: [source],
            latestTag: { _ in "v2" },
            deliver: { _, _ in throw URLError(.cannotConnectToHost) }
        )
        XCTAssertFalse(failed)
        XCTAssertEqual(defaults.string(forKey: source.lastTagKey), "v1")

        let succeeded = await PluginUpdateMonitor.check(
            defaults: defaults,
            sources: [source],
            latestTag: { _ in "v2" },
            deliver: { _, _ in }
        )
        XCTAssertTrue(succeeded)
        XCTAssertEqual(defaults.string(forKey: source.lastTagKey), "v2")
    }

    func testFirstTagCreatesSilentBaseline() async throws {
        let suite = "PluginUpdateMonitorTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = UpdateReleaseSource(
            repo: "owner/repo",
            lastTagKey: "lastTag",
            title: "Title",
            body: { $0 }
        )
        var deliveries = 0

        let succeeded = await PluginUpdateMonitor.check(
            defaults: defaults,
            sources: [source],
            latestTag: { _ in "v1" },
            deliver: { _, _ in deliveries += 1 }
        )

        XCTAssertTrue(succeeded)
        XCTAssertEqual(deliveries, 0)
        XCTAssertEqual(defaults.string(forKey: source.lastTagKey), "v1")
    }
}
