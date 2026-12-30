import XCTest
@testable import UnleashedCompanion

@MainActor
final class TransferActivityReporterTests: XCTestCase {
    func testHeartbeatKeepsTransferActiveUntilEnd() async throws {
        var events: [String] = []
        let reporter = TransferActivityReporter(
            channel: .ble,
            heartbeatInterval: 0.02,
            reasonProvider: { nil },
            commandSender: { command, _ in events.append(command) }
        )

        reporter.begin("firmware packages")
        try await Task.sleep(nanoseconds: 75_000_000)
        reporter.end()

        XCTAssertEqual(events.first, "transfer_begin")
        XCTAssertGreaterThanOrEqual(
            events.filter { $0 == "transfer_progress" }.count,
            2
        )
        XCTAssertEqual(events.last, "transfer_end")

        let countAfterEnd = events.count
        try await Task.sleep(nanoseconds: 40_000_000)
        XCTAssertEqual(events.count, countAfterEnd)
    }

    func testUnavailableTransportDoesNotSendEvents() async throws {
        var events: [String] = []
        let reporter = TransferActivityReporter(
            channel: .ble,
            heartbeatInterval: 0.01,
            reasonProvider: { "not ready" },
            commandSender: { command, _ in events.append(command) }
        )

        reporter.begin("firmware packages")
        try await Task.sleep(nanoseconds: 35_000_000)
        reporter.end()

        XCTAssertTrue(events.isEmpty)
    }

    func testPrepareDoesNotBlockAndDelayedFAB2SendsSingleBegin() async throws {
        var ready = false
        var events: [String] = []
        let reporter = TransferActivityReporter(
            channel: .ble,
            heartbeatInterval: 0.02,
            reasonProvider: { ready ? nil : "FAB2 not negotiated" },
            commandSender: { command, _ in events.append(command) }
        )

        let started = Date()
        let available = await reporter.prepare(timeout: 3)
        XCTAssertFalse(available)
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.5)

        reporter.begin("firmware packages")
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(events.isEmpty, "No event is sent before FAB2 is available.")

        ready = true
        try await Task.sleep(nanoseconds: 140_000_000)
        reporter.end()

        XCTAssertEqual(events.filter { $0 == "transfer_begin" }.count, 1)
        XCTAssertEqual(events.first, "transfer_begin")
        XCTAssertGreaterThanOrEqual(events.filter { $0 == "transfer_progress" }.count, 1)
        XCTAssertEqual(events.last, "transfer_end")
    }
}
