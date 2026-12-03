import Foundation
import XCTest
@testable import UnleashedCompanion

final class FirmwareReleaseLabelTests: XCTestCase {
    func testStandaloneStableKeepsItsChannelAndLeadingZeroes() {
        XCTAssertEqual(release("t-flppr-fw-012", .stable).catalogLabel, "Stable 012")
    }

    func testStandaloneDevKeepsItsChannelAndIteration() {
        XCTAssertEqual(release("t-dev-012-001", .dev).catalogLabel, "Dev 012-001")
    }

    func testOnlyDevBuildDoesNotCollapseToTheStableLineLabel() {
        let dev = release("t-dev-012-001", .dev)
        let groups = FirmwareReleaseGrouping.group([dev])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.releases.count, 1)
        XCTAssertEqual(groups.first?.releases.first?.catalogLabel, "Dev 012-001")
    }

    func testMultipleDevBuildsRetainEveryFullIdentity() {
        let groups = FirmwareReleaseGrouping.group([
            release("t-dev-012-002", .dev), release("t-dev-012-001", .dev),
        ])
        XCTAssertEqual(groups.map(\.line), ["012"])
        XCTAssertEqual(groups.first?.releases.map(\.catalogLabel), ["Dev 012-002", "Dev 012-001"])
    }

    func testStableAndDevFromTheSameLineStayDistinct() {
        let groups = FirmwareReleaseGrouping.group([
            release("t-dev-012-001", .dev), release("t-flppr-fw-012", .stable),
        ])
        XCTAssertEqual(groups.map(\.id), ["dev-012", "main-012"])
        XCTAssertEqual(groups.flatMap(\.releases).map(\.catalogLabel), ["Dev 012-001", "Stable 012"])
    }

    func testLegacyLabelsRetainAllVersionComponents() {
        XCTAssertEqual(release("t-dev-089-040-001", .dev).catalogLabel, "Dev 089-040-001")
        XCTAssertEqual(release("t-flppr-fw-089-039", .stable).catalogLabel, "Stable 089-039")
        XCTAssertEqual(release("tmwhflpprarf089-039", .stable).catalogLabel, "Stable 089-039")
    }

    func testUnknownOrIncompleteIdentityIsNotSilentlyTruncated() {
        XCTAssertEqual(release("unknown", .stable).catalogLabel, "Stable unknown")
        XCTAssertEqual(release("t-dev-", .dev).catalogLabel, "Dev t-dev-")
    }

    func testDisplayLabelsDoNotChangeTransferOrGroupingIdentity() {
        let dev = release("t-dev-012-001", .dev)
        XCTAssertEqual(dev.version, "t-dev-012-001")
        XCTAssertEqual(dev.updateDirectoryName, "f7-update-t-dev-012-001")
        XCTAssertEqual(dev.cacheFileName, "flipper-z-f7-update-t-dev-012-001.tgz")
        XCTAssertEqual(dev.versionLine, "012")
        XCTAssertEqual(dev.buildLabel, "Beta 001")
    }

    private func release(_ version: String, _ channel: TumoflipFirmwareChannel) -> FirmwareRelease {
        FirmwareRelease(id: version, tag: version, title: version, version: version,
                        channel: channel, publishedAt: Date(timeIntervalSince1970: 1000), notes: "",
                        updaterURL: URL(string: "https://example.invalid/flipper-z-f7-update-\(version).tgz")!,
                        updaterSize: 1, updaterSHA256: nil, checksumsURL: nil, manifestURL: nil)
    }
}
