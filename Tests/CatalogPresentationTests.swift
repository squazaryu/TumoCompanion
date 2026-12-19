import XCTest
@testable import UnleashedCompanion

final class CatalogPresentationTests: XCTestCase {
    @MainActor
    func testInstalledListUsesTheDisplayedCategoryAndSearchWithoutNewRequests() {
        func app(_ category: String, _ name: String) -> CatalogApplication {
            CatalogApplication(id: name, categoryID: category, alias: "entry_\(name)", author: "QA", downloads: 0,
                currentVersion: .init(id: name, name: name, version: "1", shortDescription: "", description: nil,
                                      changelog: nil, currentBuild: nil, iconURI: "", screenshots: [], links: nil))
        }
        let model = CatalogListViewModel()
        model.sort = .installed
        model.apps = [app("a", "Timer"), app("b", "Tea timer"), app("a", "Clock")]
        model.selectedCategory = .init(id: "a", name: "Tools", color: "", iconURI: nil, applications: 2)
        model.query = " TIMER "
        XCTAssertEqual(model.visibleApps.map(\.id), ["Timer"])
        model.query = "entry_clock"
        XCTAssertEqual(model.visibleApps.map(\.id), ["Clock"])
        model.query = "Tea"
        XCTAssertTrue(model.visibleApps.isEmpty)
        model.selectedCategory = nil
        XCTAssertEqual(model.visibleApps.map(\.id), ["Tea timer"])
        model.sort = .recent
        XCTAssertEqual(model.visibleApps, model.apps, "Do not filter server-side search a second time")
    }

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
