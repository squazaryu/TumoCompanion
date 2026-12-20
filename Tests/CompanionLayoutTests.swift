import XCTest
import SwiftUI
@testable import UnleashedCompanion

final class CompanionLayoutTests: XCTestCase {
    func testDisplayNameOnlyStripsTheWellKnownBluetoothPrefix() {
        XCTAssertEqual(PocketStyle.displayName(" Flipper TUMOFLIP "), "TUMOFLIP")
        XCTAssertEqual(PocketStyle.displayName("Comfy"), "Comfy")
        XCTAssertEqual(PocketStyle.displayName("Flipper Zero"), "Flipper Zero")
        XCTAssertEqual(PocketStyle.displayName(nil), "Flipper Zero")
    }

    @MainActor
    func testUnpinnedToolsFitInTheDrawerWithoutScrolling() throws {
        let all = HomeToolCatalog.all
        for size in [CGSize(width: 320, height: 450), CGSize(width: 560, height: 250)] {
            let layout = DashboardLayout(size: size, type: .accessibility5, toolCount: 0)
            let empty = LiveDeckToolsQuickAccessCard(tools: [], layout: layout) { _ in XCTFail() }
                .environment(\.dynamicTypeSize, .xxLarge)
            let card = ImageRenderer(content: empty)
            card.proposedSize = ProposedViewSize(width: layout.wide ? 286 : 304, height: nil)
            XCTAssertLessThanOrEqual(try XCTUnwrap(card.uiImage).size.height, layout.quickHeight)

            let panel = LiveDeckToolsPanel(tools: all, wide: layout.wide, isOpen: .constant(true)) { _ in XCTFail() }
                .environment(\.dynamicTypeSize, .accessibility5)
                .background(Color(uiColor: .systemBackground))
            let drawer = ImageRenderer(content: panel)
            drawer.proposedSize = ProposedViewSize(width: size.width - 24, height: nil)
            let image = try XCTUnwrap(drawer.uiImage)
            XCTAssertLessThanOrEqual(image.size.width, size.width - 24)
            XCTAssertLessThanOrEqual(image.size.height, size.height - layout.inset)
            let shot = XCTAttachment(image: image)
            shot.name = "All tools \(Int(size.width))"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    @MainActor
    func testRealDashboardAtShortAndWideContentSizes() throws {
        // Render the actual body without DevicesView's connection lifecycle.
        // The proposed rect already excludes tab and navigation bars.
        let monitor = ConnectionMonitor(probe: { XCTFail("Unexpected probe"); throw CancellationError() })
        let control = FlipperControl()
        let updates = UpdatesCoordinator()
        let examples: [(CGSize, DynamicTypeSize, ColorScheme)] = [
            (.init(width: 320, height: 450), .large, .light),
            (.init(width: 375, height: 527), .accessibility3, .dark),
            (.init(width: 430, height: 738), .large, .light),
            (.init(width: 560, height: 260), .accessibility5, .dark),
            (.init(width: 720, height: 352), .large, .light),
            (.init(width: 820, height: 900), .large, .dark)
        ]
        for (size, type, scheme) in examples {
            let home = LiveDeckHomeView(path: .constant([]), refreshAction: { XCTFail("Unexpected refresh") })
                .environmentObject(FlipperBLE.shared)
                .environmentObject(monitor)
                .environmentObject(control)
                .environmentObject(updates)
                .environmentObject(TransferChannelStore.shared)
                .environment(\.dynamicTypeSize, type)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: home)
            renderer.proposedSize = ProposedViewSize(size)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size, size)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Home viewport \(Int(size.width))x\(Int(size.height)) \(type)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testBluetoothGuidanceIsSpecificAndOnlyAppearsWhenActionIsNeeded() {
        XCTAssertEqual(HomeConnectionGuidance(.poweredOff)?.title, "Bluetooth is off")
        XCTAssertEqual(HomeConnectionGuidance(.unauthorized)?.title, "Bluetooth access is off")
        for state: FlipperConnectionState in [.disconnected, .connecting, .scanning, .connected, .ready] {
            XCTAssertNil(HomeConnectionGuidance(state))
        }
    }

    func testStoppingDiscoveryRetainsBothTheResultsAndARefreshAction() {
        XCTAssertEqual(HomeDiscoveryControls(state: .scanning, hasResults: true), .nearby(refresh: false))
        XCTAssertEqual(HomeDiscoveryControls(state: .disconnected, hasResults: true), .nearby(refresh: true))
        XCTAssertEqual(HomeDiscoveryControls(state: .disconnected, hasResults: false), .refresh)
        XCTAssertEqual(HomeDiscoveryControls(state: .ready, hasResults: true), .refresh)
        for state: FlipperConnectionState in [.unauthorized, .poweredOff, .scanning, .connecting] {
            XCTAssertEqual(HomeDiscoveryControls(state: state, hasResults: false), .none)
        }
    }

    @MainActor
    func testCoreTextColorsAreReadableOnCardsInBothThemes() throws {
        func luminance(_ color: UIColor, traits: UITraitCollection) throws -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
            let rgb = color.resolvedColor(with: traits)
            XCTAssertTrue(rgb.getRed(&r, green: &g, blue: &b, alpha: &alpha))
            XCTAssertEqual(alpha, 1, accuracy: 0.001)
            func linear(_ c: CGFloat) -> Double {
                c <= 0.04045 ? Double(c) / 12.92 : pow((Double(c) + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        for style: UIUserInterfaceStyle in [.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let card = try luminance(.secondarySystemGroupedBackground, traits: traits)
            for color in [Theme.accent, Theme.success, Theme.secondaryText] {
                let text = try luminance(UIColor(color), traits: traits)
                let contrast = (max(card, text) + 0.05) / (min(card, text) + 0.05)
                XCTAssertGreaterThanOrEqual(contrast, 4.5, "\(color), style \(style.rawValue)")
            }
        }
    }

    @MainActor
    func testResponsiveCardsKeepContentWithinTheProposedWidth() throws {
        let cases: [(CGFloat, DynamicTypeSize, ColorScheme)] = [
            (320, .large, .light), (390, .large, .dark), (375, .accessibility3, .light),
            (430, .accessibility5, .dark)
        ]
        for (width, type, scheme) in cases {
            let content = VStack(spacing: 12) {
                RelayControlCard(lastCommand: nil, bridgeEnabled: false, route: "Auto (HA → Sber)") { _ in
                    XCTFail("Rendering must not send a command")
                }
                SectionCard(title: "Sber account", systemImage: "person.badge.key.fill",
                            accessory: AnyView(StatusPill(text: "Not linked", color: Theme.warning))) {
                    RelayDeviceIDHint(value: "not-an-id")
                }
                SectionCard(title: "Sources", systemImage: "shippingbox") {
                    SourceRow(icon: "cube", tint: Theme.info, title: "Firmware packages",
                              subtitle: "Stable channel", badge: .updatesAvailable(12, of: 42), busy: false)
                    InlineActionConfirmationRow(
                        title: "Clean up 2 obsolete paths?", detail: "Other files will be kept.",
                        confirmTitle: "Clean Up", confirmRole: .destructive, accessibilityIdentifier: "fixture",
                        confirmAccessibilityLabel: "Confirm cleanup", onCancel: {}, onConfirm: { XCTFail() }
                    )
                }
            }
            .padding(12)
            .background(Color(uiColor: .systemGroupedBackground))
            .environment(\.dynamicTypeSize, type)
            .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: content)
            renderer.proposedSize = ProposedViewSize(width: width, height: nil)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size.width, width, accuracy: 1, "\(type) in \(scheme)")
            let attachment = XCTAttachment(image: image)
            attachment.name = "Responsive cards \(Int(width)) \(scheme) \(type)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testCommunitySummaryDistinguishesReviewFromDeletion() {
        XCTAssertNil(CommunityRouteSummary([]).text)
        XCTAssertNil(CommunityRouteSummary([.missing]).text)
        XCTAssertEqual(CommunityRouteSummary([.removable, .removable, .review(.canonicalMissing)]).text,
                       "2 to clean · 1 to review")
        XCTAssertEqual(CommunityRouteSummary([nil, .needsMigration, .recovery, .missing]).text,
                       "1 to move · 1 to recover · 1 unchecked")
        XCTAssertEqual(CommunityRouteSummary([.review(.legacyUnrecognized)]).symbol, "doc.text.magnifyingglass")
        XCTAssertEqual(CommunityRouteSummary([.removable]).symbol, "trash")
    }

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

    func testDashboardNeverOverflowsBetweenBreakpoints() {
        for count in 0...6 {
            for type: DynamicTypeSize in [.large, .accessibility5] {
                for width in [320, 375, 390, 430, 560, 680, 740, 820] {
                    let minimum = width < 560 ? 440 : 250
                    for height in minimum...900 {
                        let size = CGSize(width: width, height: height)
                        let layout = DashboardLayout(size: size, type: type, toolCount: count)
                        guard layout.requiredHeight <= size.height,
                              layout.toolHeight >= 44, layout.sourceHeight >= 44 else {
                            return XCTFail("Overflow at \(size): \(layout.requiredHeight), type \(type), \(count) tools")
                        }
                    }
                }
            }
        }
    }

    func testFewerPinsMakeRoomWithoutReorderingTheUpdateGrid() {
        let size = CGSize(width: 375, height: 615)
        let few = DashboardLayout(size: size, type: .large, toolCount: 3)
        let all = DashboardLayout(size: size, type: .large, toolCount: 6)
        XCTAssertEqual(few.sourcesHeight, few.sectionHeight + 2 * few.sourceHeight)
        XCTAssertEqual(all.sourcesHeight, all.sectionHeight + 2 * all.sourceHeight)
        XCTAssertGreaterThanOrEqual(few.sourceHeight, all.sourceHeight)
        XCTAssertLessThan(few.quickHeight, all.quickHeight)
    }

    func testTypicalPhonePreservesTheMirrorAndVisibleLabels() {
        let layout = DashboardLayout(size: CGSize(width: 390, height: 714), type: .large)
        XCTAssertGreaterThanOrEqual(layout.previewHeight, 120)
        XCTAssertFalse(layout.iconTools)
        XCTAssertEqual(layout.toolColumns, 3)
        XCTAssertGreaterThanOrEqual(layout.toolHeight, 72)
        XCTAssertLessThanOrEqual(layout.requiredHeight, 714)
    }
}
