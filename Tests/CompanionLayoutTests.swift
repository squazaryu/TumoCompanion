import XCTest
import SwiftUI
@testable import UnleashedCompanion

final class CompanionLayoutTests: XCTestCase {
    @MainActor
    func testScreenReaderGetsBoundedProgressAndNotAnExpression() {
        func message(_ fraction: Double?, detail: String? = nil) -> String {
            UnifiedProgressView(title: "Downloading", detail: detail, fraction: fraction).progressAccessibilityValue
        }
        XCTAssertEqual(message(0.42, detail: "42 of 100"), "42 percent · 42 of 100")
        XCTAssertEqual(message(1.2), "100 percent")
        XCTAssertEqual(message(-0.2), "0 percent")
        XCTAssertEqual(message(nil, detail: "Checking"), "Checking")
        XCTAssertEqual(message(.nan), "In progress")
        XCTAssertEqual(message(.infinity, detail: ""), "In progress")
    }

    func testDashboardChoosesLayoutByAvailableSpaceNotPhoneModel() {
        let sizes = [
            CGSize(width: 320, height: 450), CGSize(width: 375, height: 550),
            CGSize(width: 390, height: 655), CGSize(width: 440, height: 740),
            CGSize(width: 620, height: 267), CGSize(width: 740, height: 300),
            CGSize(width: 820, height: 920)
        ]
        for size in sizes {
            for type: DynamicTypeSize in [.small, .large, .xLarge, .xxxLarge, .accessibility5] {
                let layout = DashboardLayout(size: size, type: type)
                XCTAssertLessThanOrEqual(layout.requiredHeight, size.height, "\(type) at \(size)")
                XCTAssertGreaterThanOrEqual(layout.toolHeight, 44)
                XCTAssertGreaterThanOrEqual(layout.sourceHeight, 44)
            }
        }
    }
}
