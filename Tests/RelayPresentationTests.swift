import XCTest
@testable import UnleashedCompanion

final class RelayPresentationTests: XCTestCase {
    func testDeviceIDHintMatchesTrimmedASCIIServerFormat() {
        let sample = String(repeating: "0av9", count: 5)
        XCTAssertEqual(RelayPresentation.deviceIDFormat(" \t"), .empty)
        XCTAssertEqual(RelayPresentation.deviceIDFormat(" \(sample)\t"), .valid)
        // RelayExecutor trims .whitespaces only; pasted line breaks still reach the server.
        XCTAssertEqual(RelayPresentation.deviceIDFormat(" \n"), .invalid)
        XCTAssertEqual(RelayPresentation.deviceIDFormat(" \(sample)\n"), .invalid)
        XCTAssertEqual(RelayPresentation.deviceIDFormat(String(sample.dropLast())), .invalid)
        XCTAssertEqual(RelayPresentation.deviceIDFormat(sample + "a"), .invalid)
        for character in ["w", "A", "-", " ", "а", "５"] {
            XCTAssertEqual(RelayPresentation.deviceIDFormat(String(sample.dropLast()) + character), .invalid)
        }
    }

    func testRejectedDeviceIDExplainsTheFormatWithoutEchoingTheServerBody() {
        let response = "Sber → HTTP 400: invalid CommandRequest.DeviceId: [0-9a-v]{20} (sample-body)"
        let message = RelayPresentation.activityMessage(response, succeeded: false)
        XCTAssertTrue(message.contains("HTTP 400"))
        XCTAssertTrue(message.contains("Sber"))
        XCTAssertTrue(message.contains("20"))
        XCTAssertTrue(message.contains("a–v"))
        XCTAssertFalse(message.contains("sample-body"))
        XCTAssertEqual(RelayPresentation.activityMessage(response, succeeded: true), response)
    }

    func testOtherFailuresAreNotMisreportedAsInvalidDeviceID() {
        for message in ["HTTP 400: invalid CommandRequest.Action", "HTTP 401", "No connection"] {
            XCTAssertEqual(RelayPresentation.activityMessage(message, succeeded: false), message)
        }
    }
}
