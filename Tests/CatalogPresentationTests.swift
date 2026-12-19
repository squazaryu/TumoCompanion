import XCTest
@testable import UnleashedCompanion

final class CatalogPresentationTests: XCTestCase {
    func testReinstallFailureTakesPrecedenceOverPreviousInstallation() {
        let message = "Не удалось завершить операцию"
        let notice = CatalogInstallNotice.resolve(
            failure: message, protectionReason: nil, isReady: true, installedPath: "/sample"
        )
        XCTAssertEqual(notice, .failure(message))
    }

    func testDisconnectDoesNotHideTheFailureThatJustOccurred() {
        let notice = CatalogInstallNotice.resolve(
            failure: "E42", protectionReason: nil, isReady: false, installedPath: "/sample"
        )
        XCTAssertEqual(notice, .failure("E42"))
    }

    func testProtectionAndConnectionStillTakePrecedenceOverCachedPath() {
        XCTAssertEqual(CatalogInstallNotice.resolve(
            failure: nil, protectionReason: "Restricted", isReady: false, installedPath: "/sample"
        ), .protected("Restricted"))
        XCTAssertEqual(CatalogInstallNotice.resolve(
            failure: nil, protectionReason: nil, isReady: false, installedPath: "/sample"
        ), .disconnected)
    }

    func testReadyAppOnlyShowsInstalledWhenThereIsAPathAndNoFailure() {
        XCTAssertEqual(CatalogInstallNotice.resolve(
            failure: nil, protectionReason: nil, isReady: true, installedPath: "/sample"
        ), .installed("/sample"))
        XCTAssertNil(CatalogInstallNotice.resolve(
            failure: nil, protectionReason: nil, isReady: true, installedPath: nil
        ))
    }
}
