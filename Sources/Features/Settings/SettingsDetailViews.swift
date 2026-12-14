import SwiftUI
import UIKit
import UserNotifications

struct ConnectivitySettingsView: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var deviceServices: DeviceServiceCoordinator
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var buddy = BuddyRelay.shared
    @State private var confirmForgetSavedFlipper = false

    var body: some View {
        CardScroll {
            ConnectionHealthCard()
            SectionCard(title: "Connection", systemImage: "antenna.radiowaves.left.and.right") {
                Toggle(isOn: $ble.keepAlive) {
                    Label("Keep bridge alive in background", systemImage: "bolt.horizontal.circle")
                }
                .tint(Theme.accent)
                Text("Allows Bluetooth events and reconnection while backgrounded. iOS can still suspend or terminate the app; force-quitting prevents automatic recovery. Channel checks run only in the foreground and yield to transfers.")
                    .settingsDescription()
            }

            SectionCard(title: "Transfer", systemImage: "arrow.up.arrow.down") {
                HStack {
                    Label("RPC chunk size", systemImage: "square.stack.3d.up")
                    Spacer()
                    Text("\(settings.transferChunkKiB) KiB")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(Theme.accent)
                }
                Slider(
                    value: Binding(
                        get: { Double(settings.transferChunkKiB) },
                        set: { settings.transferChunkKiB = Int($0.rounded()) }
                    ),
                    in: Double(TransferTuning.minimumChunkKiB)...Double(TransferTuning.maximumChunkKiB),
                    step: 1
                )
                .tint(Theme.accent)
                .accessibilityIdentifier("transfer-chunk-size")
                Text("Larger chunks cut BLE round trips for apps and firmware staging. The effective limit is the Flipper firmware RPC buffer; use 8 KiB only with a firmware build that advertises at least that much credit.")
                    .settingsDescription()
            }

            SectionCard(title: "Saved Flipper", systemImage: "arrow.triangle.2.circlepath") {
                Button(role: .destructive) {
                    confirmForgetSavedFlipper = true
                } label: {
                    Label("Forget saved Flipper and scan", systemImage: "trash")
                }
                .accessibilityIdentifier("ble-forget-saved-flipper")
                Text("Clears the last Flipper identifier used for automatic reconnection and starts a fresh scan. Use this after resetting the Flipper's Bluetooth keys, replacing the device, or if the app keeps reconnecting to a stale link.")
                    .settingsDescription()
                if ble.state == .scanning {
                    Text("Scanning for Flippers…")
                        .font(.caption2)
                        .foregroundStyle(Theme.info)
                }
            }
            .alert("Forget saved Flipper?", isPresented: $confirmForgetSavedFlipper) {
                Button("Cancel", role: .cancel) {}
                Button("Forget and scan", role: .destructive) {
                    ble.forgetSavedConnection()
                }
            } message: {
                Text("The saved Flipper identifier will be removed from this iPhone. Pairing in iOS Settings is not changed.")
            }

            SectionCard(title: "Device services", systemImage: "iphone.and.arrow.forward") {
                Toggle(isOn: $deviceServices.locationEnabled) {
                    serviceRow(title: "Share iPhone location", systemImage: "location.fill", status: deviceServices.locationState)
                }
                .tint(Theme.accent)
                .accessibilityIdentifier("device-services-location")
                Text("Lets a connected Flipper request one GPS fix. Background requests require Always Location and stop after every reply.")
                    .settingsDescription()

                Divider().opacity(0.4)

                Toggle(isOn: $deviceServices.networkEnabled) {
                    serviceRow(title: "Allow safe HTTPS", systemImage: "network", status: deviceServices.networkState)
                }
                .tint(Theme.accent)
                .accessibilityIdentifier("device-services-network")
                Text("Allows bounded Weather, Place, Release and diagnostic HTTPS requests. Raw sockets, redirects and Flipper-supplied hosts stay blocked.")
                    .settingsDescription()

                if deviceServices.locationState == .denied || deviceServices.locationState == .foregroundOnly {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                if let error = deviceServices.lastError {
                    Text("Last error: \(error)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Theme.accent)
                }
                NavigationLink { FieldServicesView() } label: {
                    Label("Field Services settings", systemImage: "location.viewfinder")
                }
                .accessibilityIdentifier("field-services-settings-link")
            }
            .onAppear { deviceServices.prepareBackgroundLocationAuthorization() }
            .onChange(of: deviceServices.locationEnabled) { _, enabled in
                if enabled { deviceServices.prepareBackgroundLocationAuthorization() }
            }

            SectionCard(title: "Claude Buddy", systemImage: "bell.badge") {
                Toggle(isOn: $buddy.enabled) {
                    Label("Claude Buddy passthrough", systemImage: "bell.badge")
                }
                .tint(Theme.accent)
                if buddy.enabled {
                    HStack {
                        Image(systemName: buddy.active ? "dot.radiowaves.left.and.right" : "moon.zzz")
                            .foregroundStyle(buddy.active ? Theme.success : .secondary)
                        Text(buddy.active ? "Active — RPC is paused" : "Idle — RPC is available")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let last = buddy.lastEvent {
                        Text("Last: \(last)").font(.caption2).foregroundStyle(.secondary)
                    }
                    Text("↓ \(buddy.bytesDown) B  ·  ↑ \(buddy.bytesUp) B")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Text("Passthrough arms only while the Claude Buddy app is active on the Flipper. Otherwise normal RPC access remains available.")
                    .settingsDescription()
            }
        }
        .navigationTitle("Connectivity")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func serviceRow(title: String, systemImage: String, status: DeviceServiceState) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Text(status.label)
                .font(.caption)
                .foregroundStyle(status == .inUse ? Theme.success : .secondary)
        }
    }
}

struct AutomationSettingsView: View {
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        CardScroll(refreshAction: refresh) {
            SectionCard(title: "Notifications", systemImage: "bell") {
                HStack {
                    Label("Update notifications", systemImage: "bell.badge")
                    Spacer()
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(status == .authorized ? Theme.success : .secondary)
                }
                if status == .notDetermined {
                    Button("Enable notifications") {
                        PluginUpdateMonitor.enableIfNeeded()
                        Task {
                            try? await Task.sleep(nanoseconds: 800_000_000)
                            await refresh()
                        }
                    }
                } else if status == .denied {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Text("Checks when the app opens and whenever iOS grants background time. Pull down on this screen to re-read the current permission state.")
                    .settingsDescription()
            }
        }
        .navigationTitle("Automation")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
    }

    private var statusText: String {
        switch status {
        case .authorized, .provisional, .ephemeral: return "On"
        case .denied: return "Off"
        default: return "Not set"
        }
    }

    private func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        status = settings.authorizationStatus
    }
}

struct DeveloperSettingsView: View {
    @StateObject private var githubAuth = GitHubAuthStore.shared

    var body: some View {
        CardScroll {
            GitHubAccessCard(auth: githubAuth)
            DiagnosticsCard()
        }
        .navigationTitle("Developer")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var ble: FlipperBLE

    var body: some View {
        CardScroll {
            SectionCard(title: "About", systemImage: "info.circle") {
                HStack {
                    Text("Version").foregroundStyle(.secondary)
                    Spacer()
                    Text(BuildInfo.label)
                        .font(.system(.footnote, design: .monospaced))
                        .accessibilityIdentifier("about-app-version")
                }
                Divider().opacity(0.4)
                HStack {
                    Text("App Bridge").foregroundStyle(.secondary)
                    Spacer()
                    Text(ble.state == .ready ? (ble.appBridgeV2 ? "v2 (FAB2)" : "v1 (FAB1)") : "—")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(ble.appBridgeV2 ? Theme.success : .secondary)
                }
                Divider().opacity(0.4)
                Button { settings.onboardingDone = false } label: {
                    Label("Show intro again", systemImage: "questionmark.circle")
                }
                Text("App Bridge negotiates automatically on connect: v2 (FAB2) when supported, otherwise v1 (FAB1).")
                    .settingsDescription()
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum DiagnosticHelpTopic: String, Identifiable {
    case appBridge, tumoVM, tumoCard, tumoFabric

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appBridge: return "App Bridge Console"
        case .tumoVM: return "TumoVM NFC Smoke"
        case .tumoCard: return "TumoCard NFC Smoke"
        case .tumoFabric: return "TumoFabric Counter"
        }
    }

    var explanation: String {
        switch self {
        case .appBridge:
            return "Sends manual App Bridge v2 (FAB2) commands and shows raw replies. Use it to diagnose the bridge protocol, capabilities and framing."
        case .tumoVM:
            return "Runs a small NFC transport and state-restoration check against TumoVM. It verifies that the NFC session can open, exchange data and return control safely."
        case .tumoCard:
            return "Checks the TumoCard application identifiers and the shared NFC/USB state. It is intended for protocol diagnostics, not for everyday card use."
        case .tumoFabric:
            return "Exercises a FAB2 session counter, sequence handling, replay protection and idempotency. It helps find duplicated or out-of-order bridge requests."
        }
    }
}

private struct DiagnosticsCard: View {
    @State private var helpTopic: DiagnosticHelpTopic?

    var body: some View {
        CollapsibleCard(title: "Diagnostics", systemImage: "stethoscope", startExpanded: false) {
            diagnosticRow(title: "App Bridge Console", systemImage: "terminal", help: .appBridge) { AppBridgeConsoleView() }
            Divider().opacity(0.4)
            diagnosticRow(title: "TumoVM NFC Smoke", systemImage: "wave.3.right.circle", help: .tumoVM) { TumoVMNFCSmokeView() }
            Divider().opacity(0.4)
            diagnosticRow(title: "TumoCard NFC Smoke", systemImage: "rectangle.stack.badge.person.crop", help: .tumoCard) { TumoCardNFCSmokeView() }
            Divider().opacity(0.4)
            diagnosticRow(title: "TumoFabric Counter", systemImage: "point.3.connected.trianglepath.dotted", help: .tumoFabric) { TumoFabricView() }
        }
        .sheet(item: $helpTopic) { topic in
            NavigationStack {
                ScrollView {
                    Text(topic.explanation)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle(topic.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { helpTopic = nil } }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func diagnosticRow<Destination: View>(
        title: String,
        systemImage: String,
        help: DiagnosticHelpTopic,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        HStack(spacing: 12) {
            NavigationLink(destination: destination()) {
                Label(title, systemImage: systemImage)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { helpTopic = help } label: {
                Image(systemName: "questionmark.circle").font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            .accessibilityLabel("About \(title)")
        }
    }
}
