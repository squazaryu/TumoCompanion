import XCTest
@testable import UnleashedCompanion

final class ReadStatePresentationTests: XCTestCase {
    @MainActor
    func testBothInstalledListsPreserveReadableFilesWhenAnotherFolderFails() async throws {
        let item = FlipperFile(name: "Timer.FAP", path: "/ext/apps/Tools/Timer.FAP", isDirectory: false, size: 5)
        let result = try await InstalledAppsSnapshot.read { path in
            switch path {
            case "/ext/apps":
                return ["Tools", "Examples"].map {
                    FlipperFile(name: $0, path: path + "/" + $0, isDirectory: true, size: 0)
                }
            case "/ext/apps/Tools":
                return [item, FlipperFile(name: "notes.txt", path: path + "/notes.txt", isDirectory: false, size: 1)]
            case "/ext/apps/Examples":
                throw CocoaError(.fileReadUnknown)
            default:
                XCTFail("Unexpected read: \(path)")
                return []
            }
        }
        XCTAssertEqual(result.files, [item])
        XCTAssertEqual(result.state, .partial)
        XCTAssertFalse(result.state.showsEmptyResults)
    }

    @MainActor
    func testDeviceReadFailureIsNotTheSameAsAnEmptyCatalog() async throws {
        let empty = try await InstalledAppsSnapshot.read { _ in [] }
        XCTAssertEqual(empty.state, .complete)
        XCTAssertTrue(empty.files.isEmpty)
        let failure = try await InstalledAppsSnapshot.read { _ in throw CocoaError(.fileReadUnknown) }
        XCTAssertEqual(failure.state, .failed)
        XCTAssertFalse(failure.state.showsEmptyResults)
    }

    @MainActor
    func testCancelledReadMustNotReplaceAnInstalledList() async {
        do {
            _ = try await InstalledAppsSnapshot.read { _ in throw CancellationError() }
            XCTFail("Cancellation should be propagated")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testOnlyCompleteReadCanConfirmAnEmptyList() {
        XCTAssertTrue(InstalledAppsReadState.complete.showsEmptyResults)
        XCTAssertEqual(InstalledAppsReadState.complete.navigationTitle(count: 0), "Installed (0)")
        for state in [InstalledAppsReadState.idle, .loading, .partial, .failed] {
            XCTAssertFalse(state.showsEmptyResults)
            XCTAssertEqual(state.navigationTitle(count: 0), "Installed")
        }
    }

    func testOnlyCompleteReadShowsATotalWhenSomeRowsAreAvailable() {
        XCTAssertEqual(InstalledAppsReadState.complete.navigationTitle(count: 12), "Installed (12)")
        XCTAssertEqual(InstalledAppsReadState.partial.navigationTitle(count: 4), "Installed")
        XCTAssertEqual(InstalledAppsReadState.loading.navigationTitle(count: 12), "Installed")
        XCTAssertEqual(InstalledAppsReadState.failed.navigationTitle(count: 12), "Installed")
    }
}
