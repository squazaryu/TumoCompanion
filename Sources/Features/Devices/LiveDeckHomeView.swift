import SwiftUI

/// DEBUG UI input only: exercise the real placeholder/pixel renderer instead
/// of substituting the decorative mock screen. Never changes BLE state.
private enum ConsoleRendererFixture: String {
    case preparing, pixels

    static let samplePixels: [Bool] = (0..<(128 * 64)).map { offset in
        let x = offset % 128, y = offset / 128
        return x < 2 || x > 125 || y < 2 || y > 61 ||
            (x > 12 && x < 116 && y > 12 && y < 52 && (x % 16 < 2 || y % 12 < 2))
    }
}

/// Retrying a scan cannot fix either of these system-level states.
struct HomeConnectionGuidance {
    let title: String
    let message: String

    init?(_ state: FlipperConnectionState) {
        switch state {
        case .poweredOff:
            title = "Bluetooth is off"
            message = "Turn on Bluetooth in iPhone Settings, then return to Home."
        case .unauthorized:
            title = "Bluetooth access is off"
            message = "Allow TumoCompanion in Settings → Privacy & Security → Bluetooth."
        default:
            return nil
        }
    }
}

/// Stopping discovery intentionally preserves the last results. Keep the
/// manual refresh reachable from that same menu until a new scan starts.
enum HomeDiscoveryControls: Equatable {
    case none
    case nearby(refresh: Bool)
    case refresh

    init(state: FlipperConnectionState, hasResults: Bool) {
        switch state {
        case .disconnected: self = hasResults ? .nearby(refresh: true) : .refresh
        case .scanning, .connecting: self = hasResults ? .nearby(refresh: false) : .none
        case .connected, .ready: self = .refresh
        case .poweredOff, .unauthorized: self = .none
        }
    }
}

/// Compact Home dashboard for the connected Flipper.
///
/// Children observe their own frame and update streams. A new mirrored frame
/// must not cause the entire dashboard layout to be recalculated.
struct LiveDeckHomeView: View {
    @EnvironmentObject private var ble: FlipperBLE
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var path: [HomeTileID]
    @ObservedObject private var homeLayout = HomeLayoutStore.shared
    let refreshAction: () async -> Void

    #if DEBUG
    private var rendererFixture: ConsoleRendererFixture? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-console-render-qa"),
              arguments.indices.contains(index + 1) else { return nil }
        return ConsoleRendererFixture(rawValue: arguments[index + 1])
    }
    private var connectionPreview: ConnectionStatus? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-connection-status-qa"),
              arguments.indices.contains(index + 1) else { return nil }
        return ConnectionStatus(rawValue: arguments[index + 1])
    }
    private var automationPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("-live-deck-connected-qa") || connectionPreview != nil || rendererFixture != nil
    }
    #else
    private var automationPreview: Bool { false }
    private var connectionPreview: ConnectionStatus? { nil }
    private var rendererFixture: ConsoleRendererFixture? { nil }
    #endif

    private func navigate(_ tile: HomeTileID) {
        path.append(tile)
    }

    private var moreTools: [HomeToolSpec] {
        HomeToolCatalog.all.filter { !homeLayout.isToolQuickAccess($0.id) }
    }

    @Environment(\.dynamicTypeSize) private var type
    @State private var showTools = false
    @State private var refreshing = false
    @State private var showingGuidance = false

    private var guidance: HomeConnectionGuidance? {
        automationPreview ? nil : HomeConnectionGuidance(ble.state)
    }

    private func refresh() {
        guard !refreshing else { return }
        refreshing = true
        Task {
            defer { refreshing = false }
            await refreshAction()
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = DashboardLayout(size: proxy.size, type: type, toolCount: homeLayout.toolsQuickAccessIDs.count)
            ZStack(alignment: .bottom) {
                Group {
                    if layout.wide {
                        HStack(alignment: .top, spacing: layout.gap) {
                            VStack(spacing: layout.gap) {
                                console(layout)
                                quickAccess(layout)
                            }
                            .frame(minWidth: layout.iconTools ? 286 : nil)
                            VStack(spacing: layout.gap) {
                                sources(layout)
                                toolsButton
                            }
                        }
                    } else {
                        VStack(spacing: layout.gap) {
                            console(layout)
                            sources(layout)
                            quickAccess(layout)
                            toolsButton
                        }
                    }
                }
                .frame(maxWidth: layout.wide ? 1060 : 600)
                .padding(.horizontal, proxy.size.width < 365 ? 8 : 12)
                .padding(.vertical, layout.inset)
                .accessibilityHidden(showTools)
                // A short pan used to be cancelled by the enclosing scroll
                // view. Preserve that distinction now the dashboard is fixed:
                // a drag must never activate the source under the finger.
                .highPriorityGesture(DragGesture(minimumDistance: 12))

                if showTools {
                    Color.black.opacity(0.25)
                        .contentShape(Rectangle())
                        .onTapGesture { showTools = false }
                        .accessibilityHidden(true)
                    LiveDeckToolsPanel(tools: moreTools, wide: layout.wide, isOpen: $showTools, onNavigate: navigate)
                        .frame(maxWidth: layout.wide ? 900 : 570)
                        .padding(.horizontal, 12)
                        .padding(.bottom, layout.inset)
                        .accessibilityAddTraits(.isModal)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: showTools)
        }
        .background(Color(.systemGroupedBackground))
        .onDisappear { showTools = false }
        .onChange(of: path) { showTools = false }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if let guidance {
                    Button { showingGuidance = true } label: {
                        Image(systemName: "exclamationmark.circle")
                    }
                    .accessibilityLabel(guidance.title)
                    .accessibilityHint("Shows instructions for reconnecting")
                } else {
                    switch HomeDiscoveryControls(state: ble.state, hasResults: !ble.discovered.isEmpty) {
                    case .nearby(let allowRefresh):
                        NearbyFlipperMenu(onRefresh: allowRefresh && !refreshing ? refresh : nil)
                    case .refresh:
                        Button(action: refresh) {
                            Image(systemName: "arrow.clockwise")
                        }
                        .disabled(refreshing)
                        .accessibilityLabel("Refresh connection")
                    case .none:
                        EmptyView()
                    }
                }
            }
        }
        .alert(guidance?.title ?? "Bluetooth", isPresented: $showingGuidance, presenting: guidance) { _ in
            Button("OK", role: .cancel) {}
        } message: { item in
            Text(item.message)
        }
    }

    private func console(_ layout: DashboardLayout) -> some View {
        LiveDeckConsoleCard(
            onScreen: { navigate(.screen) },
            onNavigate: navigate,
            automationPreview: automationPreview,
            previewStatus: connectionPreview,
            rendererFixture: rendererFixture,
            compact: layout.compact
        )
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(height: layout.consoleHeight)
    }

    private func sources(_ layout: DashboardLayout) -> some View {
        LiveDeckSourcesCard(
            onOpenCenter: { navigate(.updates) },
            onNavigate: navigate,
            automationPreview: automationPreview,
            layout: layout
        )
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(height: layout.sourcesHeight, alignment: .top)
    }

    private func quickAccess(_ layout: DashboardLayout) -> some View {
        LiveDeckToolsQuickAccessCard(tools: homeLayout.toolsQuickAccessTiles, layout: layout, onNavigate: navigate)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(height: layout.quickHeight, alignment: .top)
    }

    private var toolsButton: some View {
        LiveDeckToolsButton(count: moreTools.count) { showTools = true }
    }
}

private struct LiveDeckConsoleCard: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var connection: ConnectionMonitor
    @EnvironmentObject private var control: FlipperControl
    @EnvironmentObject private var transfer: TransferChannelStore
    @State private var previewHeight = ConsolePreviewMetrics.minimumHeight

    let onScreen: () -> Void
    let onNavigate: (HomeTileID) -> Void
    let automationPreview: Bool
    let previewStatus: ConnectionStatus?
    let rendererFixture: ConsoleRendererFixture?
    let compact: Bool

    private var isReady: Bool {
        if let rendererFixture { return rendererFixture == .pixels }
        return automationPreview || ble.state == .ready
    }

    private var placeholderTitle: String {
        if rendererFixture == .preparing || ble.state == .connected { return "Preparing RPC" }
        if let guidance = HomeConnectionGuidance(ble.state) { return guidance.title }
        if ble.state == .connecting { return "Connecting…" }
        if ble.state == .scanning { return "Searching…" }
        return "Connect Flipper"
    }

    private var displayName: String {
        #if DEBUG
        if automationPreview && ProcessInfo.processInfo.arguments.contains("-pocket-long-name-qa") {
            return "Flipper TUMOFLIP WORKSHOP"
        }
        #endif
        return automationPreview ? "Flipper TUMOFLIP" : (ble.connectedName ?? "Flipper Zero")
    }

    private var displayedBattery: Int? {
        automationPreview ? 79 : ble.battery
    }

    private var tint: Color {
        status.color
    }

    private var status: ConnectionStatus {
        previewStatus ?? (automationPreview ? .ready : connection.status)
    }

    private var bridgeTitle: String {
        guard isReady else { return "No bridge" }
        guard automationPreview || ble.supportsAppBridge else { return "No bridge" }
        return automationPreview || ble.appBridgeV2 ? "Bridge v2" : "Bridge —"
    }

    private var channelTitle: String {
        transfer.activeChannel == .usb ? "USB" : "BLE"
    }

    private var statusRailFont: Font {
        .system(size: 12, weight: .semibold, design: .rounded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 7) {
            if !compact {
                Label("FLIPPER CONSOLE", systemImage: "rectangle.on.rectangle")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .tracking(0.8)
                    .accessibilityAddTraits(.isHeader)
            }

            HStack(alignment: .top, spacing: compact ? 8 : 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Button(action: onScreen) {
                        ZStack {
                            if isReady {
                                if automationPreview && rendererFixture == nil {
                                    LiveDeckPreviewScreen(battery: displayedBattery ?? 0)
                                        .transition(.opacity)
                                } else {
                                    FlipperScreenCanvas(pixels: rendererFixture == .pixels ? ConsoleRendererFixture.samplePixels : control.screenPixels)
                                        .frame(maxWidth: .infinity)
                                        .frame(minHeight: 108, maxHeight: .infinity)
                                        .transition(.opacity)
                                }
                            } else {
                                VStack(spacing: 6) {
                                    Image(systemName: "rectangle.on.rectangle.slash")
                                        .font(.title3)
                                    Text(placeholderTitle)
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(Color.white.opacity(0.86))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 108, maxHeight: .infinity)
                            }
                        }
                        .frame(height: previewHeight)
                        .modifier(FlipperScreenFreshness(
                            receivedAt: automationPreview ? .distantFuture : control.lastScreenFrameAt,
                            status: status
                        ))
                        .background(isReady ? Color(red: 0.96, green: 0.55, blue: 0.06) : Color.black.opacity(0.9),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Flipper screen")
                    .accessibilityValue(!isReady ? placeholderTitle : (rendererFixture == .pixels ? "Device screen" : "Screen preview"))
                }
                .frame(maxHeight: .infinity)
                .layoutPriority(1)

                VStack(alignment: .leading, spacing: 6) {
                    Text(displayName)
                        .font(.callout.weight(.bold))
                        .accessibilityIdentifier("home-device-name")
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    LiveDeckConsoleActionList(onNavigate: onNavigate)
                }
                .frame(minWidth: 134, maxWidth: 166, alignment: .leading)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: ConsoleControlsHeightKey.self, value: geometry.size.height)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("console-right-controls")
            }
            .fixedSize(horizontal: false, vertical: true)
            .onPreferenceChange(ConsoleControlsHeightKey.self, perform: updatePreviewHeight)

            // The status rail belongs to the whole console card, not only the
            // screen column. A full-width rail keeps longer states such as
            // "Connecting" readable and leaves room for the battery glyph.
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(tint)
                        .frame(width: 6, height: 6)
                    Text(status.title)
                        .font(statusRailFont)
                        .accessibilityIdentifier("connection-status-title")
                }
                .frame(maxWidth: .infinity, alignment: .center)

                metadataDivider

                if let battery = displayedBattery {
                    LiveDeckBattery(level: battery, showsIcon: true, valueFont: statusRailFont)
                        .frame(maxWidth: .infinity, alignment: .center)
                    metadataDivider
                }

                HStack(spacing: 4) {
                    Image(systemName: transfer.activeChannel.systemImage)
                        .font(.caption2.weight(.medium))
                    Text(channelTitle)
                        .font(statusRailFont)
                        .accessibilityIdentifier("console-channel")
                }
                .frame(maxWidth: .infinity, alignment: .center)

                metadataDivider
                Text(bridgeTitle)
                    .font(statusRailFont)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .font(statusRailFont)
            .foregroundStyle(Color(uiColor: .label).opacity(0.78))
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.055), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .contain)

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: tint, padding: compact ? 7 : 10)
    }

    private func updatePreviewHeight(_ measured: CGFloat) {
        guard measured.isFinite, measured > 0 else { return }
        let next = ConsolePreviewMetrics.height(matchingControls: measured)
        guard next != previewHeight else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { previewHeight = next }
    }

    private var metadataDivider: some View {
        Text("·")
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

private struct ConsoleControlsHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Stable visual fixture for UI screenshots. A real connected device always
/// uses the live pixel buffer; the fixture prevents an empty automation buffer
/// from looking like a broken orange panel during design review.
private struct LiveDeckPreviewScreen: View {
    let battery: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.on.rectangle")
                Text("TUMOFLIP")
                Spacer()
                Text("BLE")
                Image(systemName: battery > 20 ? "battery.75percent" : "battery.25percent")
            }
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)
            .frame(height: 20)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.black.opacity(0.65)).frame(height: 1)
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CONNECTED")
                    Text("APP BRIDGE")
                }
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("READY")
                    Text("\(battery)%")
                }
                .font(.system(size: 8, weight: .bold, design: .monospaced))
            }
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.black.opacity(0.78))
        .frame(maxWidth: .infinity)
        .frame(minHeight: 108, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.62, blue: 0.12), Color(red: 0.93, green: 0.48, blue: 0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1)
        }
    }
}

private struct LiveDeckConsoleActionList: View {
    let onNavigate: (HomeTileID) -> Void

    private let tiles: [HomeTileID] = [.info, .files, .apps, .backup]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
            ForEach(tiles) { tile in
                Button { onNavigate(tile) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tile.systemImage)
                            .font(.subheadline.weight(.medium))
                        Text(tile.title)
                            .font(.caption2.weight(.medium))
                    }
                    .lineLimit(1)
                    .foregroundStyle(.primary.opacity(0.82))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tile == .info ? "Info" : "Open \(tile.title)")
            }
        }
    }
}

/// An arbitrary number of discoveries can arrive without pushing anything
/// off the dashboard. The system menu identifies same-name devices too.
private struct NearbyFlipperMenu: View {
    @EnvironmentObject private var ble: FlipperBLE
    let onRefresh: (() -> Void)?

    var body: some View {
        Menu {
            ForEach(ble.discovered) { flipper in
                Button { ble.connect(flipper.id) } label: {
                    Text(flipper.name)
                    Text("\(flipper.id.uuidString.prefix(8)) · \(flipper.rssi) dBm")
                }
            }
            if let onRefresh {
                Divider()
                Button("Refresh connection", systemImage: "arrow.clockwise", action: onRefresh)
            }
        } label: {
            Label("Nearby (\(ble.discovered.count))", systemImage: "wave.3.right")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityLabel("Nearby Flippers")
        .accessibilityValue("\(ble.discovered.count)")
    }
}

private struct LiveDeckSourcesCard: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var updates: UpdatesCoordinator

    let onOpenCenter: () -> Void
    let onNavigate: (HomeTileID) -> Void
    let automationPreview: Bool
    let layout: DashboardLayout

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Label("SOURCES", systemImage: "square.stack.3d.up")
                    .font(.caption.weight(.bold))
                    .tracking(0.5)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(action: onOpenCenter) {
                    HStack(spacing: 4) {
                        Text("Open center")
                        Image(systemName: "chevron.right").font(.caption2.bold())
                    }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open updates center")
                .accessibilityIdentifier("updates-open-center")
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 4)
            .lineLimit(1)
            .minimumScaleFactor(0.86)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6),
                                    count: layout.gridSources ? 2 : 1), spacing: 0) {
                source("Firmware", "Device release channel", "cpu", firmwareStatus, .firmware, "firmware")
                source("FW Packages", "Firmware add-ons", "shippingbox", packageStatus, .packages, "packages")
                source("Community Apps", "Community Pack", "square.grid.2x2", communityStatus, .communityApps, "community")
                source("ESP32", "Board firmware", "memorychip", esp32Status, .esp32, "esp32")
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .card(tint: Theme.accent, padding: 0)
    }

    private func source(_ title: String, _ subtitle: String, _ symbol: String,
                        _ status: LiveDeckSourceStatus, _ destination: HomeTileID, _ id: String) -> some View {
        Button { onNavigate(destination) } label: {
            LiveDeckSourceRow(title: title, subtitle: subtitle, status: status,
                              systemImage: symbol, layout: layout)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(status.title)")
        .accessibilityIdentifier("updates-source-\(id)")
    }

    private var firmwareStatus: LiveDeckSourceStatus {
        if automationPreview {
            return .ready("Ready")
        }

        guard updates.firmware.hasBeenOpened else {
            return .waiting("On demand")
        }

        switch updates.firmware.phase {
        case .loading, .preparing, .verifying:
            return .loading(.init(kind: .checking))
        case .downloading(_, let fraction):
            return .loading(.init(kind: .downloading, progress: fraction))
        case .staging(_, _, let doneBytes, let totalBytes):
            let progress = totalBytes > 0 ? Double(doneBytes) / Double(totalBytes) : nil
            return .loading(.init(
                kind: .transferring,
                progress: progress,
                progressText: progress.map(Self.percentText)
            ))
        case .failed:
            return .attention("Retry")
        case .done:
            return .ready("Ready")
        case .idle, .ready:
            return ble.state == .ready ? .ready("Ready") : .waiting("Waiting")
        }
    }

    private var packageStatus: LiveDeckSourceStatus {
        switch updates.packages.phase {
        case .checking:
            return .loading(.init(kind: .checking))
        case .syncingCatalog:
            return .loading(.init(kind: .transferring, label: "Syncing catalog"))
        case .downloading:
            return .loading(.init(kind: .downloading))
        case .installing(let done, let total, let file):
            return .loading(packageActivity(done: done, total: total, file: file))
        case .cleaning(let done, let total, _):
            return .loading(.init(
                kind: .cleaning,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total),
                label: "Cleaning"
            ))
        case .failed:
            return .attention("Retry")
        case .done, .ready:
            return updates.packages.manifest != nil ? .ready("Ready") : .waiting("On demand")
        case .idle:
            return updates.packages.manifest != nil ? .ready("Ready") : .waiting("On demand")
        }
    }

    private var communityStatus: LiveDeckSourceStatus {
        switch updates.plugins.phase {
        case .fetching:
            return .loading(.init(kind: .checking))
        case .downloading:
            return .loading(.init(kind: .downloading))
        case .scanning(let done, let total):
            return .loading(.init(
                kind: .checking,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .installing(let done, let total):
            if let detail = updates.plugins.installDetail,
               detail.total > 0,
               detail.sent < detail.total {
                let progress = Double(detail.sent) / Double(detail.total)
                return .loading(.init(
                    kind: .transferring,
                    progress: progress,
                    progressText: Self.percentText(progress)
                ))
            }
            return .loading(.init(
                kind: .installing,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .cleaning(let done, let total):
            return .loading(.init(
                kind: .cleaning,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total),
                label: "Cleaning"
            ))
        case .verifying(let done, let total), .reviewingRoutes(let done, let total):
            return .loading(.init(
                kind: .checking,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .failed:
            return .attention("Retry")
        case .needsBaseline:
            return .attention("Review")
        case .done, .idle:
            if updates.plugins.validating { return .loading(.init(kind: .checking)) }
            if !updates.plugins.pendingProtectedReview.isEmpty ||
                updates.plugins.cleanupReviewCount > 0 || updates.plugins.uncheckedCleanupCount > 0 {
                return .attention("Review")
            }
            if !updates.plugins.updates.isEmpty { return .ready("Updates") }
            if updates.plugins.cleanupActionCount > 0 { return .attention("Clean Up") }
            if case .done = updates.plugins.phase { return .ready("Ready") }
            return .waiting("On demand")
        }
    }

    private var esp32Status: LiveDeckSourceStatus {
        let updater = updates.esp32
        if updater.busy {
            let status = updater.status?.lowercased() ?? ""
            let progressText = updater.progressText ?? updater.progress.map(Self.percentText)
            if status.contains("download") {
                return .loading(.init(
                    kind: .downloading,
                    progress: updater.progress,
                    progressText: progressText
                ))
            }
            if status.contains("writ") || status.contains("staging") || status.contains("upload") {
                return .loading(.init(
                    kind: .transferring,
                    progress: updater.progress,
                    progressText: progressText
                ))
            }
            return .loading(.init(kind: .checking))
        }
        if updater.manifestError != nil || (updater.latestTag == nil && updater.status != nil) {
            return .attention("Retry")
        }
        if updater.updateAvailable {
            return .ready("Updates")
        }
        if updater.latestTag != nil {
            return .ready("Ready")
        }
        return .waiting("On demand")
    }

    private func packageActivity(
        done: Int,
        total: Int,
        file: String
    ) -> LiveDeckSourceActivity {
        let lowercased = file.lowercased()
        let progress = Self.fraction(done: done, total: total)
        let count = Self.countText(done: done, total: total)

        if lowercased.hasPrefix("uploading") {
            let transferProgress = lowercased
                .split(separator: "·")
                .last
                .flatMap { token -> Double? in
                    let value = token.trimmingCharacters(in: .whitespaces)
                    guard value.hasSuffix("%"), let percent = Double(value.dropLast()) else { return nil }
                    return percent / 100
                }
            return .init(
                kind: .transferring,
                progress: transferProgress ?? progress,
                progressText: transferProgress.map(Self.percentText) ?? count
            )
        }
        if lowercased.hasPrefix("verifying") {
            return .init(kind: .checking, progress: progress, progressText: count)
        }
        return .init(kind: .installing, progress: progress, progressText: count)
    }

    private static func fraction(done: Int, total: Int) -> Double? {
        guard total > 0 else { return nil }
        return min(1, max(0, Double(done) / Double(total)))
    }

    private static func countText(done: Int, total: Int) -> String {
        guard total > 0 else { return "" }
        return "\(min(total, max(0, done)))/\(total)"
    }

    private static func percentText(_ progress: Double) -> String {
        "\(Int((min(1, max(0, progress)) * 100).rounded()))%"
    }
}

private struct LiveDeckSourceRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let status: LiveDeckSourceStatus
    let systemImage: String
    let layout: DashboardLayout

    var body: some View {
        HStack(spacing: layout.gridSources ? 6 : 10) {
            if !layout.narrowSources {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: layout.gridSources ? 17 : 22)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(layout.narrowSources && title == "Community Apps" ? "Community" : title)
                    .font(layout.gridSources ? .caption.weight(.semibold) : .subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if layout.gridSources {
                    statusView
                } else if layout.sourceHeight >= 48 && status.activity == nil {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !layout.gridSources { statusView }
        }
        .padding(.horizontal, layout.gridSources ? 4 : 6)
        .frame(maxWidth: .infinity)
        .frame(height: layout.sourceHeight)
        .overlay(alignment: .top) {
            Rectangle().fill(Color(uiColor: .separator)).opacity(0.55)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: status)
    }

    @ViewBuilder
    private var statusView: some View {
        if let activity = status.activity {
            LiveDeckSourceActivityView(activity: activity)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
        } else {
            HStack(spacing: 6) {
                Circle()
                    .fill(status.tint)
                    .frame(width: 6, height: 6)
                Text(status.title)
                    .font(.caption.weight(.regular))
                    .foregroundStyle(status.tint == .secondary ? Theme.secondaryText : status.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .fixedSize(horizontal: !layout.gridSources, vertical: false)
        }
    }
}

private struct LiveDeckSourceActivityView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    let activity: LiveDeckSourceActivity

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(Theme.accent.opacity(0.18), lineWidth: 2)

                if let progress = activity.normalizedProgress {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            Theme.accent,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.2),
                            value: progress
                        )
                } else {
                    Circle()
                        .trim(from: 0.08, to: 0.72)
                        .stroke(
                            Theme.accent,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(isSpinning && !reduceMotion ? 360 : 0))
                        .animation(
                            reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false),
                            value: isSpinning
                        )
                }

                Image(systemName: activity.kind.systemImage)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 18, height: 18)

            ViewThatFits(in: .horizontal) {
                Text(activity.displayTitle).fixedSize(horizontal: true, vertical: false)
                Text(activity.progressText.flatMap { $0.isEmpty ? nil : $0 } ?? activity.label)
                    .minimumScaleFactor(0.82)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(activity.displayTitle)
        .onAppear {
            if !reduceMotion { isSpinning = true }
        }
    }
}

struct LiveDeckToolsQuickAccessCard: View {
    let tools: [HomeToolSpec]
    let layout: DashboardLayout
    let onNavigate: (HomeTileID) -> Void

    var body: some View {
        let columns = layout.toolColumns
        VStack(alignment: .leading, spacing: 6) {
            if !layout.iconTools {
                Label("QUICK ACCESS", systemImage: "square.grid.3x2")
                    .font(.caption.weight(.bold))
                    .tracking(0.5)
                    .foregroundStyle(Theme.accent)
                    .frame(height: 16)
                    .accessibilityAddTraits(.isHeader)
            }
            if tools.isEmpty {
                Text("Pin tools in Settings → Home dashboard.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } else {
                Grid(horizontalSpacing: layout.iconTools ? 2 : 6, verticalSpacing: 6) {
                    ForEach(Array(stride(from: 0, to: tools.count, by: columns)), id: \.self) { start in
                        GridRow {
                            ForEach(tools[start..<min(start + columns, tools.count)]) { tool in
                                toolButton(tool)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: layout.iconTools ? 6 : 7)
    }

    private func toolButton(_ tool: HomeToolSpec) -> some View {
        Button { onNavigate(tool.id) } label: {
            VStack(spacing: 3) {
                Image(systemName: tool.systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tool.tint)
                if !layout.iconTools {
                    Text(tool.title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .lineLimit(layout.toolHeight >= 60 ? 2 : 1)
                        .minimumScaleFactor(0.77)
                }
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: layout.toolHeight)
            .background(Color.primary.opacity(0.045),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(tool.title)")
        .accessibilityShowsLargeContentViewer { Label(tool.title, systemImage: tool.systemImage) }
    }
}

private struct LiveDeckToolsButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                Text("TOOLS").tracking(0.7)
                Spacer()
                Text("\(count)").monospacedDigit().foregroundStyle(Color(uiColor: .secondaryLabel))
                Image(systemName: "chevron.up")
            }
            .font(.caption.weight(.bold))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.25), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tools")
        .accessibilityValue("\(count) available, collapsed")
    }
}

struct LiveDeckToolsPanel: View {
    let tools: [HomeToolSpec]
    let wide: Bool
    @Binding var isOpen: Bool
    let onNavigate: (HomeTileID) -> Void

    var body: some View {
        let columns = wide ? 4 : 2
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("MORE TOOLS", systemImage: "folder")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 4)
                Text("\(tools.count) available")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button { isOpen = false } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close tools")
            }
            if tools.isEmpty {
                Text("All tools are in Quick Access.").font(.subheadline)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns),
                          spacing: 6) {
                    ForEach(tools) { tool in
                        Button {
                            isOpen = false
                            onNavigate(tool.id)
                        } label: {
                            Label(tool.title, systemImage: tool.systemImage)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                                .multilineTextAlignment(.leading)
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open \(tool.title)")
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityAction(.escape) { isOpen = false }
    }
}

private struct LiveDeckBattery: View {
    let level: Int
    var showsIcon = true
    var valueFont: Font = .caption2.weight(.bold)

    private var tint: Color {
        level <= 15 ? Theme.danger : level <= 30 ? Theme.accent : Theme.success
    }

    var body: some View {
        HStack(spacing: 4) {
            if showsIcon {
                Image(systemName: batteryImage)
                    .font(.caption.weight(.semibold))
            }
            Text("\(level)%")
                .font(valueFont)
        }
        .foregroundStyle(tint)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Battery \(level) percent")
    }

    private var batteryImage: String {
        switch level {
        case ...10: return "battery.0"
        case ...35: return "battery.25"
        case ...60: return "battery.50"
        case ...85: return "battery.75"
        default: return "battery.100"
        }
    }
}

private enum LiveDeckSourceActivityKind: Equatable {
    case checking
    case downloading
    case transferring
    case installing
    case cleaning

    var defaultLabel: String {
        switch self {
        case .checking: return "Checking"
        case .downloading: return "Downloading"
        case .transferring: return "Transferring"
        case .installing: return "Installing"
        case .cleaning: return "Cleaning"
        }
    }

    var systemImage: String {
        switch self {
        case .checking: return "magnifyingglass"
        case .downloading: return "arrow.down.circle"
        case .transferring: return "arrow.up.arrow.down.circle"
        case .installing: return "checkmark.circle"
        case .cleaning: return "trash"
        }
    }
}

private struct LiveDeckSourceActivity: Equatable {
    let kind: LiveDeckSourceActivityKind
    let progress: Double?
    let progressText: String?
    let label: String

    init(
        kind: LiveDeckSourceActivityKind,
        progress: Double? = nil,
        progressText: String? = nil,
        label: String? = nil
    ) {
        self.kind = kind
        self.progress = progress
        self.progressText = progressText
        self.label = label ?? kind.defaultLabel
    }

    var normalizedProgress: CGFloat? {
        progress.map { CGFloat(min(1, max(0, $0))) }
    }

    var displayTitle: String {
        guard let progressText, !progressText.isEmpty else { return label }
        return "\(label) \(progressText)"
    }
}

private enum LiveDeckSourceStatus: Equatable {
    case ready(String)
    case loading(LiveDeckSourceActivity)
    case waiting(String)
    case attention(String)

    var title: String {
        switch self {
        case .ready(let value), .waiting(let value), .attention(let value): return value
        case .loading(let activity): return activity.displayTitle
        }
    }

    var activity: LiveDeckSourceActivity? {
        if case .loading(let activity) = self { return activity }
        return nil
    }

    var tint: Color {
        switch self {
        case .ready: return Theme.success
        case .loading: return Theme.accent
        case .waiting: return .secondary
        case .attention: return Theme.danger
        }
    }
}

private extension PluginUpdater {
    var isBusy: Bool {
        if validating { return true }
        switch phase {
        case .fetching, .downloading, .scanning, .installing, .cleaning, .verifying, .reviewingRoutes:
            return true
        default:
            return false
        }
    }
}

/// Kept as a compatibility model for the existing Customize Home screen.
struct DashTileSpec {
    let title: String
    let systemImage: String
    let tint: Color
}
