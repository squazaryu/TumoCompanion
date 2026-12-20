#if targetEnvironment(simulator)
import UIKit
import XCTest
@testable import UnleashedCompanion

final class PocketIconOptionTests: XCTestCase {
    func testPocketAndLegacyMappingsRemainDistinct() {
        let options = AppIconOption.allCases
        XCTAssertEqual(options.map(\.alternateName), [
            nil, "AppIcon-Tide", "AppIcon-Dolphin", "AppIcon-Green", "AppIcon-Purple", "AppIcon-Mono",
        ])
        XCTAssertEqual(options.map(\.label), [
            "Dolphin", "Tide", "Classic Light", "Classic Dark", "Clear · Light", "Clear · Dark",
        ])
        XCTAssertEqual(Set(options.map(\.id)).count, options.count)
        XCTAssertEqual(options.filter(\.isFeatured), [.primary, .tide])
        XCTAssertEqual(AppIconOption.primary.assetName, "PocketDolphinPreview")
        XCTAssertEqual(AppIconOption.tide.assetName, "PocketTidePreview")
    }

    func testCompiledAppDeclaresEveryIcon() throws {
        let icons = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let primary = try XCTUnwrap(icons["CFBundlePrimaryIcon"] as? [String: Any])
        XCTAssertEqual(primary["CFBundleIconName"] as? String, "AppIcon")
        let alternate = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
        for name in AppIconOption.allCases.compactMap(\.alternateName) {
            XCTAssertNotNil(alternate[name], "Missing alternate icon \(name)")
        }
    }

    @MainActor
    func testEveryChooserRowHasRealArtwork() async {
        for option in AppIconOption.allCases {
            XCTAssertNotNil(UIImage(named: option.assetName), option.label)
        }
    }

    @MainActor
    func testPocketPreviewsHaveSeparateLightAndDarkArtwork() async throws {
        for option in AppIconOption.allCases where option.isFeatured {
            func artwork(_ style: UIUserInterfaceStyle) throws -> Data {
                let traits = UITraitCollection(userInterfaceStyle: style)
                let image = try XCTUnwrap(UIImage(named: option.assetName, in: .main, compatibleWith: traits))
                XCTAssertEqual(image.size.width, image.size.height)
                return try XCTUnwrap(image.pngData())
            }
            XCTAssertNotEqual(try artwork(.light), try artwork(.dark), option.assetName)
        }
    }

    func testOnlyConfirmedIconChangesSucceed() {
        let tide = AppIconOption.tide
        XCTAssertNil(tide.changeError(actualName: "AppIcon-Tide", error: nil))
        XCTAssertNil(AppIconOption.primary.changeError(actualName: nil, error: nil))
        XCTAssertNotNil(tide.changeError(actualName: nil, error: nil))
        XCTAssertNotNil(AppIconOption.primary.changeError(actualName: "AppIcon-Dolphin", error: nil))
        let denied = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Denied"])
        XCTAssertTrue(tide.changeError(actualName: "AppIcon-Tide", error: denied)?.contains("Denied") == true)
    }
}
#endif
