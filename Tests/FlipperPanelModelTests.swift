import XCTest
import UIKit
@testable import UnleashedCompanion

final class FlipperPanelModelTests: XCTestCase {
    func testVisibleOrderStartupAndLastPageProtection() throws {
        var value = FlipperPanelLayout.default
        XCTAssertTrue(value.add(.time))
        XCTAssertTrue(value.move(.time, to: 0))
        XCTAssertTrue(value.selectStart(.time))
        XCTAssertTrue(value.remove(.time))
        XCTAssertEqual(value.start, .status)
        while value.pages.count > 1 { XCTAssertTrue(value.remove(value.pages.last!)) }
        XCTAssertFalse(value.remove(value.pages[0]))
        XCTAssertEqual(value.pages, [.status])
    }

    func testNativeWireAndInvalidOrAmbiguousReplies() throws {
        let state = try FlipperPanelWire.decode(Data("schema=1;gen=4294967295;pages=203x;start=0;cycle=15;mode=1;dirty=0".utf8))
        XCTAssertEqual(state.generation, UInt32.max)
        XCTAssertEqual(state.layout.pages, [.storage, .status, .time])
        XCTAssertEqual(String(data: try FlipperPanelWire.layout(session: "1234ABCD", generation: state.generation, layout: state.layout), encoding: .utf8), "1234ABCD:4294967295:203x:0")
        XCTAssertThrowsError(try FlipperPanelWire.decode(Data("schema=1;schema=1;gen=0;pages=012x;start=0;cycle=0;mode=1;dirty=0".utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(FlipperPanelLayout.self, from: Data(#"{"pages":[0,0],"start":0}"#.utf8)))
        XCTAssertThrowsError(try FlipperPanelWire.cycle(session: "00000000", expected: 0, value: 15))
    }

    @MainActor func testBackupIsOnlyCosmeticAndVerifiedInAnIsolatedDomain() throws {
        let name = "panel-preferences-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = FlipperPanelDefaultsBackup(defaults: defaults)
        XCTAssertNil(store.load())
        let value = FlipperPanelBackup(layout: .default, cycle: 15)
        XCTAssertTrue(store.save(value))
        XCTAssertEqual(store.load(), value)
    }

    @MainActor func testEveryPreviewAndSystemIconExists() throws {
        for page in FlipperPanelPage.allCases {
            XCTAssertNotNil(UIImage(systemName: page.symbol), page.symbol)
            for count in 1...4 {
                for position in 1...count {
                    let name = "panel-\(page.rawValue)-\(position)-\(count)"
                    let image = try XCTUnwrap(UIImage(named: name), name)
                    XCTAssertEqual(image.cgImage?.width, 128)
                    XCTAssertEqual(image.cgImage?.height, 64)
                }
            }
        }
    }
}
