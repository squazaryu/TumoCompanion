#if targetEnvironment(simulator)
import UIKit
import XCTest
@testable import UnleashedCompanion

final class PocketIconOptionTests: XCTestCase {
    @MainActor
    func testStalePrimaryReadDoesNotBlockRestoringTheLauncher() async {
        var launcher: String?
        var requests: [String?] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { nil },
            setName: { name in requests.append(name); launcher = name }
        )
        await state.select(.tide)?.value
        state.refresh()
        XCTAssertEqual(launcher, "AppIcon-Tide")
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        XCTAssertNil(state.issue)
        XCTAssertNil(state.pending)

        await state.select(.primary)?.value
        XCTAssertEqual(requests, ["AppIcon-Tide", nil])
        XCTAssertNil(launcher)
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.issue)
    }

    @MainActor
    func testFreshPickerCanResetEvenIfItAlreadyReportsPrimary() async {
        var launcher: String? = "AppIcon-Tide"
        var requests: [String?] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { nil },
            setName: { name in requests.append(name); launcher = name }
        )
        await state.select(.primary)?.value
        XCTAssertEqual(requests, [nil])
        XCTAssertNil(launcher)
    }

    @MainActor
    func testFailureDuringResetPreservesAcceptedTideAndAllowsRetry() async {
        var writes: [String?] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { nil },
            setName: { name in
                writes.append(name)
                if writes.count == 2 { throw NSError(domain: "Launcher", code: 35) }
            }
        )
        await state.select(.tide)?.value
        await state.select(.primary)?.value
        state.refresh()
        XCTAssertNil(state.pending)
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        XCTAssertEqual(state.issue?.option, .primary)
        XCTAssertTrue(state.issue?.message.contains("Launcher 35") == true)
        await state.select(.primary)?.value
        XCTAssertEqual(writes, ["AppIcon-Tide", nil, nil])
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.issue)
    }

    @MainActor
    func testAcceptedChoiceSurvivesOnlyTheSameStaleReportWithoutAnyLaunchWrite() async throws {
        let suite = "icon-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var report: String?
        var writes: [String?] = []
        func picker() -> AppIconSelection {
            AppIconSelection(declared: ["AppIcon-Tide", "AppIcon-Mono"],
                             readName: { report }, setName: { writes.append($0) },
                             defaults: defaults)
        }
        let original = picker()
        await original.select(.tide)?.value
        let reopened = picker()
        XCTAssertEqual(reopened.currentName, "AppIcon-Tide")
        report = "AppIcon-Tide"
        reopened.refresh()
        report = nil
        reopened.refresh()
        XCTAssertEqual(picker().currentName, "AppIcon-Tide")
        report = "AppIcon-Mono"
        XCTAssertEqual(picker().currentName, report)
        report = nil
        XCTAssertNil(picker().currentName)
        XCTAssertEqual(writes, ["AppIcon-Tide"])
    }

    @MainActor
    func testLateTideReportCannotUndoACompletedReset() async throws {
        let suite = "icon-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var report: String?
        var writes: [String?] = []
        func picker() -> AppIconSelection {
            AppIconSelection(declared: ["AppIcon-Tide"], readName: { report },
                             setName: { writes.append($0) }, defaults: defaults)
        }
        let state = picker()
        await state.select(.tide)?.value
        await state.select(.primary)?.value
        report = "AppIcon-Tide"
        state.refresh()
        XCTAssertNil(state.currentName)
        XCTAssertNil(picker().currentName)
        XCTAssertEqual(writes, ["AppIcon-Tide", nil])
        report = nil
        state.refresh()
        XCTAssertNil(picker().currentName)
    }

    @MainActor
    func testDoubleTapIsCoalescedBeforeTheTaskStarts() async throws {
        var writes: [String?] = []
        let state = AppIconSelection(declared: ["AppIcon-Tide"], readName: { nil },
                                     setName: { writes.append($0) })
        let first = try XCTUnwrap(state.select(.tide))
        XCTAssertEqual(state.pending, .tide)
        XCTAssertNil(state.select(.primary))
        XCTAssertNil(state.select(.tide))
        await first.value
        XCTAssertEqual(writes, ["AppIcon-Tide"])
        XCTAssertNil(state.pending)
    }

    @MainActor
    func testTransientNilAfterRejectedResetDoesNotHideFailureOrSavePrimary() async throws {
        let suite = "icon-tests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var reported: String?
        func picker() -> AppIconSelection {
            AppIconSelection(declared: ["AppIcon-Tide"], readName: { reported }, setName: { name in
                reported = name
                if name == nil { throw NSError(domain: "Launcher", code: 35) }
            }, defaults: defaults)
        }
        let state = picker()
        await state.select(.tide)?.value
        await state.select(.primary)?.value
        XCTAssertNil(state.reportedName)
        XCTAssertEqual(state.issue?.option, .primary)
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        reported = "AppIcon-Tide"
        state.refresh()
        XCTAssertNotNil(state.issue)
        XCTAssertEqual(state.currentName, reported)
        XCTAssertEqual(picker().currentName, reported)
    }

    @MainActor
    func testLateTransitionToFailedTargetClearsObsoleteErrorWithoutRetry() async {
        var reported: String?
        var attempts = 0
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { reported },
            setName: { _ in
                attempts += 1
                throw NSError(domain: "Launcher", code: 35)
            }
        )
        await state.select(.tide)?.value
        state.refresh()
        XCTAssertNotNil(state.issue)
        reported = "AppIcon-Tide"
        state.refresh()
        XCTAssertNil(state.issue)
        XCTAssertEqual(state.currentName, reported)
        XCTAssertEqual(attempts, 1)
    }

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

    func testOnlySystemErrorsShowAnErrorMessage() {
        let denied = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Denied"])
        XCTAssertTrue(AppIconOption.tide.changeError(denied).contains("Denied"))
        XCTAssertTrue(AppIconOption.tide.changeError(denied).contains("Test 1"))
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
        await selection.select(.tide)?.value
        XCTAssertTrue(selection.issue?.message.contains("missing") == true)
        XCTAssertNil(selection.currentName)
        XCTAssertNil(selection.pending)
    }

    @MainActor
    func testLateConfirmationUpdatesReadbackWithoutSendingAgain() async {
        var actual: String?
        var writes: [String?] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { actual },
            setName: { writes.append($0) }
        )
        await state.select(.tide)?.value
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
        XCTAssertNil(state.reportedName)
        XCTAssertNil(state.pending)
        XCTAssertNil(state.issue)
        actual = "AppIcon-Tide"
        state.refresh()
        XCTAssertEqual(state.reportedName, actual)
        XCTAssertEqual(writes, ["AppIcon-Tide"])
    }

    @MainActor
    func testResetIsAlsoAnAcceptedChoiceWhenReadbackStaysOnTide() async {
        var reported: String? = "AppIcon-Tide"
        var writes: [String?] = []
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { reported },
            setName: { writes.append($0) }
        )
        await state.select(.primary)?.value
        state.refresh()
        XCTAssertEqual(state.reportedName, "AppIcon-Tide")
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.issue)
        XCTAssertNil(state.pending)
        reported = nil
        state.refresh()
        XCTAssertNil(state.reportedName)
        XCTAssertEqual(writes, [nil])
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
            }
        )
        await state.select(.primary)?.value
        XCTAssertNil(state.issue)
        XCTAssertNil(state.currentName)
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func testSystemErrorIsPreservedAndNeverRetried() async {
        let state = AppIconSelection(
            declared: ["AppIcon-Tide"], readName: { nil },
            setName: { _ in throw NSError(domain: "Test", code: 25, userInfo: [NSLocalizedDescriptionKey: "Denied"]) }
        )
        await state.select(.tide)?.value
        state.refresh()
        XCTAssertTrue(state.issue?.message.contains("Denied") == true)
        XCTAssertNil(state.currentName)
        XCTAssertNil(state.pending)
    }

    @MainActor
    func testPendingRequestBlocksAnotherTapWithoutError() async {
        var writes = 0
        weak var active: AppIconSelection?
        let state = AppIconSelection(
            declared: ["AppIcon-Tide", "AppIcon-Green"], readName: { nil },
            setName: { _ in
                writes += 1
                XCTAssertEqual(active?.pending, .tide)
                if writes == 1 { XCTAssertNil(active?.select(.classicDark)) }
            }
        )
        active = state
        await state.select(.tide)?.value
        XCTAssertEqual(writes, 1)
        XCTAssertNil(state.pending)
        XCTAssertNil(state.issue)
        XCTAssertEqual(state.currentName, "AppIcon-Tide")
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
            }
        )
        let change = try XCTUnwrap(state.select(.tide))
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
