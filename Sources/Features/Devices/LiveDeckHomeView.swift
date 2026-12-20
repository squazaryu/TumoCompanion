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
                            VStack(spacing: 0) {
                                console(layout)
                                quickAccess(layout)
                            }
                            .frame(minWidth: layout.iconTools ? 268 : nil)
                            VStack(spacing: 0) {
                                metadata(layout)
                                sources(layout)
                            }
                        }
                    } else {
                        VStack(spacing: layout.gap) {
                            console(layout)
                            quickAccess(layout)
                            sources(layout)
                        }
                    }
                }
                .frame(maxWidth: layout.wide ? 1060 : 600)
                .padding(.horizontal, layout.sideInset)
                .padding(.vertical, layout.inset)
                .accessibilityHidden(showTools)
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
        .background(PocketStyle.background.ignoresSafeArea())
        .onDisappear { showTools = false }
        .onChange(of: path) { showTools = false }
        .alert(guidance?.title ?? "Bluetooth", isPresented: $showingGuidance, presenting: guidance) { _ in
            Button("OK", role: .cancel) {}
        } message: { item in
            Text(item.message)
        }
    }

    @EnvironmentObject private var connection: ConnectionMonitor

    private var status: ConnectionStatus {
        connectionPreview ?? (automationPreview ? .ready : connection.status)
    }

    private var deviceTitle: String {
        #if DEBUG
        if automationPreview {
            return ProcessInfo.processInfo.arguments.contains("-pocket-long-name-qa")
                ? "TUMOFLIP WORKSHOP" : "TUMOFLIP"
        }
        #endif
        return PocketStyle.displayName(ble.connectedName)
    }

    private func console(_ layout: DashboardLayout) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                discovery
                    .frame(width: 44, height: 44)
                    .foregroundStyle(Theme.accent)
                Text(deviceTitle)
                    .font(.title2.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("home-device-name")
                    .accessibilityShowsLargeContentViewer { Text(deviceTitle) }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                connectionLabel
                    .layoutPriority(1)
            }
            .frame(height: layout.titleHeight)
            LiveDeckConsoleCard(onScreen: { navigate(.screen) }, onNavigate: navigate,
                                automationPreview: automationPreview, status: status,
                                rendererFixture: rendererFixture, height: layout.previewHeight)
            if !layout.wide { metadata(layout) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(height: layout.consoleHeight)
    }

    private func metadata(_ layout: DashboardLayout) -> some View {
        LiveDeckMetadata(automationPreview: automationPreview, preparing: rendererFixture == .preparing)
            .frame(height: layout.metadataHeight)
    }

    @ViewBuilder
    private var discovery: some View {
        if let guidance {
            Button { showingGuidance = true } label: {
                Image(systemName: "exclamationmark.circle")
                    .font(.title2).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(guidance.title)
            .accessibilityHint("Shows instructions for reconnecting")
        } else {
            let actions: HomeDiscoveryControls = automationPreview ? .refresh :
                HomeDiscoveryControls(state: ble.state, hasResults: !ble.discovered.isEmpty)
            switch actions {
            case .nearby(let allowRefresh):
                NearbyFlipperMenu(onRefresh: allowRefresh && !refreshing ? refresh : nil)
            case .refresh:
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.title2.weight(.medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(refreshing)
                .accessibilityLabel("Refresh connection")
            case .none:
                ProgressView().controlSize(.small)
            }
        }
    }

    private var connectionLabel: some View {
        HStack(spacing: 6) {
            Circle().fill(status.color).frame(width: 9, height: 9)
            Text(status.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("connection-status-title")
            if automationPreview || ble.state == .ready || ble.state == .connected {
                Menu {
                    Button("Disconnect", role: .destructive) { ble.disconnect() }
                        .disabled(automationPreview)
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Connection options")
            } else if !automationPreview && ble.state == .scanning {
                Button { ble.stopScan() } label: {
                    Image(systemName: "stop.circle").frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Stop scan")
            }
        }
    }

    private func sources(_ layout: DashboardLayout) -> some View {
        LiveDeckSourcesCard(onOpenCenter: { navigate(.updates) }, onNavigate: navigate,
                            automationPreview: automationPreview, layout: layout)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(height: layout.sourcesHeight, alignment: .top)
    }

    private func quickAccess(_ layout: DashboardLayout) -> some View {
        LiveDeckToolsQuickAccessCard(tools: homeLayout.toolsQuickAccessTiles, layout: layout,
                                     onNavigate: navigate, onOpenTools: { showTools = true })
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(height: layout.quickHeight, alignment: .top)
    }
}

enum PocketStyle {
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.084, green: 0.085, blue: 0.094, alpha: 1)
            : UIColor(red: 0.974, green: 0.965, blue: 0.948, alpha: 1)
    })

    static func displayName(_ raw: String?) -> String {
        let name = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.caseInsensitiveCompare("Flipper Zero") == .orderedSame { return "Flipper Zero" }
        guard name.hasPrefix("Flipper ") else { return name }
        return String(name.dropFirst("Flipper ".count))
    }
}

private struct LiveDeckConsoleCard: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var control: FlipperControl
    let onScreen: () -> Void
    let onNavigate: (HomeTileID) -> Void
    let automationPreview: Bool
    let status: ConnectionStatus
    let rendererFixture: ConsoleRendererFixture?
    let height: CGFloat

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

    var body: some View {
        GeometryReader { proxy in
            let controlsWidth = min(204, max(118, floor(proxy.size.width * 0.39)))
            HStack(spacing: 10) {
                Button(action: onScreen) {
                    screen
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(isReady ? Color(red: 1, green: 0.55, blue: 0) : Color(white: 0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            if isReady && automationPreview && rendererFixture == nil {
                                Image(systemName: "viewfinder")
                                    .font(.callout.bold())
                                    .foregroundStyle(Color.black)
                                    .padding(8)
                                    .accessibilityHidden(true)
                            }
                        }
                        .modifier(FlipperScreenFreshness(
                            receivedAt: automationPreview ? .distantFuture : control.lastScreenFrameAt,
                            status: status))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Flipper screen")
                .accessibilityValue(!isReady ? placeholderTitle :
                    (rendererFixture == .pixels ? "Device screen" : "Screen preview"))

                LiveDeckConsoleActionList(height: height, onNavigate: onNavigate)
                    .frame(width: controlsWidth)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("console-right-controls")
            }
            .frame(width: proxy.size.width, height: height)
        }
        .frame(height: height)
    }

    @ViewBuilder private var screen: some View {
        if isReady {
            if automationPreview && rendererFixture == nil {
                // Bundled one-bit wallpaper, only in the deterministic UI fixture.
                Image("Dolphin_L1_Laptop_128x51")
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .colorMultiply(Color(red: 1, green: 0.55, blue: 0))
                    .padding(.horizontal, 8)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
            } else {
                FlipperScreenCanvas(pixels: rendererFixture == .pixels ? ConsoleRendererFixture.samplePixels : control.screenPixels)
            }
        } else {
            VStack(spacing: 7) {
                Image(systemName: "rectangle.on.rectangle.slash").font(.title3)
                Text(placeholderTitle).font(.caption.weight(.semibold))
            }
            .foregroundStyle(Color.white.opacity(0.9))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 4)
        }
    }
}

private struct LiveDeckConsoleActionList: View {
    let height: CGFloat
    let onNavigate: (HomeTileID) -> Void

    var body: some View {
        Grid(horizontalSpacing: 7, verticalSpacing: 7) {
            GridRow { key(.info, "info.circle.fill"); key(.files, "folder") }
            GridRow { key(.apps, "square.grid.2x2.fill"); key(.backup, "clock.arrow.circlepath") }
        }
    }

    private func key(_ tile: HomeTileID, _ symbol: String) -> some View {
        Button { onNavigate(tile) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: height > 119 ? 21 : 17, weight: .medium))
                    .accessibilityHidden(true)
                Text(tile.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: (height - 7) / 2)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tile == .info ? "Info" : "Open \(tile.title)")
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
            Image(systemName: "wave.3.right")
                .font(.title2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Nearby Flippers")
        .accessibilityValue("\(ble.discovered.count)")
    }
}

private struct LiveDeckMetadata: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var transfer: TransferChannelStore
    let automationPreview: Bool
    let preparing: Bool

    private var bridge: String {
        guard !preparing, automationPreview || (ble.state == .ready && ble.supportsAppBridge) else {
            return "No bridge"
        }
        return automationPreview || ble.appBridgeV2 ? "Bridge v2" : "Bridge —"
    }

    var body: some View {
        let usb = transfer.activeChannel == .usb
        let active = automationPreview || ble.state == .ready || ble.state == .connected || usb
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(active ? Theme.success : Theme.secondaryText)
                    .frame(width: 8, height: 8)
                Text(usb ? "USB" : "BLE")
            }
            .frame(maxWidth: .infinity)
            Divider().frame(height: 13)
            Text(bridge)
                .frame(maxWidth: .infinity)
            Divider().frame(height: 13)
            Group {
                if let level = automationPreview ? 79 : ble.battery {
                    LiveDeckBattery(level: level)
                } else {
                    Label("—", systemImage: "battery.0")
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityLabel("Battery unavailable")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private struct LiveDeckBattery: View {
    let level: Int

    private var tint: Color {
        level <= 15 ? Theme.danger : level <= 30 ? Theme.accent : Theme.success
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: batteryImage)
                .symbolRenderingMode(.palette)
                .foregroundStyle(tint, Color.primary)
            Text("\(level)%").monospacedDigit()
        }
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

/// Kept as a compatibility model for the existing Customize Home screen.
struct DashTileSpec {
    let title: String
    let systemImage: String
    let tint: Color
}
