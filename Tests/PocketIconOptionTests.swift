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

    @MainActor
    func testInstalledRegistryHandlesStrippedIconsAndPadOverrides() async {
        let phone = ["CFBundleAlternateIcons": ["AppIcon-Tide": ["CFBundleIconName": "AppIcon-Tide"]]]
        let onlyPrimary = ["CFBundlePrimaryIcon": ["CFBundleIconName": "FRIcon"]]
        let info: [String: Any] = ["CFBundleIcons": phone, "CFBundleIcons~ipad": onlyPrimary]
        XCTAssertEqual(AppIconSelection.alternates(in: info, pad: false), ["AppIcon-Tide"])
        XCTAssertEqual(AppIconSelection.alternates(in: ["CFBundleIcons": phone], pad: true), ["AppIcon-Tide"])
        let stripped = AppIconSelection.alternates(in: info, pad: true)
        XCTAssertTrue(stripped.isEmpty)
        let selection = AppIconSelection(declared: stripped, readName: { nil }, setName: { _ in
            XCTFail("Do not ask UIKit for a missing icon")
        })
        XCTAssertFalse(selection.hasAlternates)
        await selection.select(.tide)
        XCTAssertTrue(selection.issue?.message.contains("missing") == true)
        XCTAssertNil(selection.currentName)
        XCTAssertNil(selection.pending)
    }

    @MainActor
    func testDelayedConfirmationReadsAgainWithoutRepeatedRequests() async {
        var actual: String?
        var writes: [String?] = []
        var delays: [Duration] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { actual },
            setName: { writes.append($0) },
            wait: { duration in
                delays.append(duration)
                if delays.count == 2 { actual = "AppIcon-Tide" }
            }
        )
        await state.select(.tide)
        XCTAssertEqual(writes, ["AppIcon-Tide"])
        XCTAssertEqual(delays.count, 2)
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        XCTAssertNil(state.pending)
        XCTAssertNil(state.issue)
        await state.select(.tide)
        XCTAssertEqual(writes.count, 1)
    }

    @MainActor
    func testUnconfirmedChangeRetainsRealSelectionUntilForegroundRefresh() async {
        var actual: String?
        var requests = 0
        var total: Duration = .zero
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { actual },
            setName: { _ in requests += 1 }, wait: { total += $0 }
        )
        await state.select(.tide)
        XCTAssertEqual(total, .seconds(3))
        XCTAssertEqual(requests, 1)
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.pending)
        XCTAssertTrue(state.issue?.message.contains("Dolphin") == true)
        state.refresh()
        XCTAssertNotNil(state.issue)
        actual = "AppIcon-Tide"
        state.refresh()
        XCTAssertNil(state.issue)
        XCTAssertEqual(state.currentName, actual)
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func testReturnToPrimaryDoesNotSendAnEmptyString() async {
        var actual: String? = "AppIcon-Tide"
        var requests = 0
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { actual },
            setName: { value in
                XCTAssertNil(value)
                actual = value
                requests += 1
            }, wait: { _ in XCTFail("No delay needed after immediate confirmation") }
        )
        await state.select(.primary)
        XCTAssertNil(state.issue)
        XCTAssertNil(state.currentName)
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func testSystemErrorIsPreservedAndNeverRetried() async {
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { nil },
            setName: { _ in throw NSError(domain: "Test", code: 25, userInfo: [NSLocalizedDescriptionKey: "Denied"]) },
            wait: { _ in XCTFail("Never retry after a UIKit failure") }
        )
        await state.select(.tide)
        state.refresh()
        XCTAssertTrue(state.issue?.message.contains("Denied") == true)
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.pending)
    }

    @MainActor
    func testPendingRequestBlocksAnotherTapAndCancelsWithoutError() async {
        var writes = 0
        weak var active: AppIconSelection?
        let state = AppIconSelection(
            declared: ["AppIcon-Tide", "AppIcon-Green"], readName: { nil },
            setName: { _ in
                writes += 1
                XCTAssertEqual(active?.pending, .tide)
                if writes == 1 { await active?.select(.classicDark) }
            }, wait: { _ in throw CancellationError() }
        )
        active = state
        await state.select(.tide)
        XCTAssertEqual(writes, 1)
        XCTAssertNil(state.pending)
        XCTAssertNil(state.issue)
        XCTAssertNil(state.currentName)
    }

    @MainActor
    func testLeavingPickerDoesNotDiscardAnIconChangeAlreadySentToUIKit() async throws {
        var actual: String?
        let started = expectation(description: "UIKit received the icon request")
        var finish: CheckedContinuation<Void, Never>?
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { actual },
            setName: { requested in
                await withCheckedContinuation { continuation in
                    finish = continuation
                    started.fulfill()
                }
                actual = requested
            }, wait: { _ in XCTFail("Cancelled observation must not keep polling") }
        )
        let change = Task { await state.select(.tide) }
        await fulfillment(of: [started], timeout: 2)
        change.cancel()
        state.refresh()
        XCTAssertEqual(state.pending, .tide)
        XCTAssertNil(state.currentName)
        try XCTUnwrap(finish).resume()
        await change.value
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        XCTAssertNil(state.pending)
        XCTAssertNil(state.issue)
    }
}
#endif
