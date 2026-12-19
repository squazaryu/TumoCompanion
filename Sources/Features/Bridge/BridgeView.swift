import SwiftUI
import Combine

/// Presentation only. Never normalize the stored ID or gate commands on this hint.
enum RelayPresentation {
    enum DeviceIDFormat { case empty, invalid, valid }

    static let deviceIDHelp = "Use 20 characters: digits 0–9 and lowercase letters a–v."

    static func deviceIDFormat(_ value: String) -> DeviceIDFormat {
        let id = value.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return .empty }
        let allowed = CharacterSet(charactersIn: "0123456789abcdefghijklmnopqrstuv")
        return id.utf8.count == 20 && id.unicodeScalars.allSatisfy(allowed.contains) ? .valid : .invalid
    }

    static func isDeviceIDRejection(_ text: String) -> Bool {
        text.localizedCaseInsensitiveContains("HTTP 400") &&
        text.localizedCaseInsensitiveContains("invalid CommandRequest.DeviceId")
    }

    static func activityMessage(_ text: String, succeeded: Bool) -> String {
        guard !succeeded, isDeviceIDRejection(text) else { return text }
        return "Sber rejected the relay device ID (HTTP 400). \(deviceIDHelp)"
    }
}

@MainActor
final class BridgeViewModel: ObservableObject {
    @Published var customAppID = "sber_relay"
    @Published var customCommand = "toggle"
    @Published var customPayload = ""

    func send(appID: String, command: String, payload: String = "") {
        FlipperBLE.shared.sendAppBridge(appID: appID, command: command,
                                        payload: Data(payload.utf8))
    }
}

// MARK: - Relay (main: control + status only)

struct BridgeView: View {
    @EnvironmentObject var ble: FlipperBLE
    @EnvironmentObject var relay: RelayExecutor

    var body: some View {
        // Stack-agnostic: pushed inside Home's NavigationStack (Relay is no longer a tab).
        CardScroll {
            RelayControlCard(lastCommand: relay.relayState, bridgeEnabled: relay.enabled, route: relay.path.label) {
                relay.test(action: $0)
            }
            // Supplementary diagnostic lines may precede the latest command in the activity list.
            if let last = relay.log.first(where: { !$0.text.hasPrefix("· ") }),
               !last.ok, RelayPresentation.isDeviceIDRejection(last.text) {
                Label("Last attempt: Sber rejected the device ID (HTTP 400). Check Relay Settings → Sber account.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(tint: Theme.danger)
            }
            if !ble.supportsAppBridge && ble.state == .ready { appBridgeWarning }
        }
        .navigationTitle("Relay")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { RelaySettingsView() } label: {
                    Label("Relay Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("relay-settings")
            }
        }
    }

    private var appBridgeWarning: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent)
            Text("App Bridge service not detected. Enable Settings → Bluetooth → App Bridge on the Flipper.")
                .font(.footnote).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: Theme.accent)
    }
}

struct RelayControlCard: View {
    let lastCommand: Bool?
    let bridgeEnabled: Bool
    let route: String
    let onAction: (String) -> Void

    var body: some View {
        SectionCard(title: "Estimated state", systemImage: "switch.2", accessory: AnyView(statePill)) {
            Text("Based on commands sent from this iPhone, not a live reading from the relay.")
                .settingsDescription()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    onButton
                    offButton
                    toggleButton.fixedSize(horizontal: true, vertical: false)
                }
                .font(.subheadline)
                VStack(spacing: 10) { actions }
            }
            Divider()
            AdaptivePair(spacing: 8) {
                StatusPill(text: bridgeEnabled ? "Bridge on" : "Bridge off",
                           color: bridgeEnabled ? Theme.success : .secondary)
            } trailing: {
                Text(route)
                    .settingsDescription()
                    .accessibilityLabel("Route: \(route)")
            }
        }
    }

    @ViewBuilder private var actions: some View {
        onButton
        offButton
        toggleButton
    }

    private var onButton: some View {
        PillButton(title: "On", systemImage: "power", tint: Theme.success) { onAction("on") }
            .accessibilityLabel("Turn relay on")
            .accessibilityIdentifier("relay-on")
    }

    private var offButton: some View {
        PillButton(title: "Off", systemImage: "poweroff", tint: .primary) { onAction("off") }
            .accessibilityLabel("Turn relay off")
            .accessibilityIdentifier("relay-off")
    }

    private var toggleButton: some View {
        PillButton(title: "Toggle", systemImage: "arrow.triangle.2.circlepath") { onAction("toggle") }
            .accessibilityLabel("Toggle relay")
            .accessibilityIdentifier("relay-toggle")
    }

    @ViewBuilder private var statePill: some View {
        if let lastCommand {
            StatusPill(text: lastCommand ? "On" : "Off", color: .secondary,
                       systemImage: lastCommand ? "lightbulb.fill" : "lightbulb")
                .accessibilityLabel(lastCommand ? "Estimated state: on" : "Estimated state: off")
        } else {
            StatusPill(text: "Unknown", color: .secondary, systemImage: "questionmark.circle")
                .accessibilityLabel("Relay state unknown")
        }
    }
}

struct RelayDeviceIDHint: View {
    let value: String

    var body: some View {
        Group {
            switch RelayPresentation.deviceIDFormat(value) {
            case .empty:
                Text("Enter the relay’s device ID, not your Sber account ID. \(RelayPresentation.deviceIDHelp)")
                    .foregroundStyle(.secondary)
            case .invalid:
                Label("Check the device ID. \(RelayPresentation.deviceIDHelp)",
                      systemImage: "exclamationmark.triangle")
            case .valid:
                Label("Format matches. This check does not verify the device.", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("relay-device-id-hint")
    }
}

// MARK: - Relay Settings (executor, routes, HA, Sber, activity log, developer)

struct RelaySettingsView: View {
    @EnvironmentObject var ble: FlipperBLE
    @EnvironmentObject var relay: RelayExecutor
    @ObservedObject private var haDiscovery = HomeAssistantDiscovery.shared
    @StateObject private var vm = BridgeViewModel()
    @State private var sberTokenInput = ""
    @State private var showSberLogin = false
    @State private var showManualToken = false
    @State private var showState = false

    var body: some View {
        CardScroll {
            executorCard
            haCard
            sberCard
            activityCard
            developerCard
        }
        .navigationTitle("Relay Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { haDiscovery.start() }
        .sheet(isPresented: $showSberLogin) {
            SberLoginView { ok in if ok { relay.sberLoginSucceeded() } }
        }
    }

    private var executorCard: some View {
        SectionCard(title: "Executor", systemImage: "antenna.radiowaves.left.and.right",
                    accessory: AnyView(
                        StatusPill(text: relay.enabled ? "Active" : "Off",
                                   color: relay.enabled ? Theme.success : .secondary)
                    )) {
            Toggle("Listen for Flipper events", isOn: $relay.enabled)
                .frame(minHeight: 44)
                .tint(Theme.accent)
            Divider().opacity(0.4)
            Menu {
                Picker("Route", selection: $relay.path) {
                    ForEach(RelayPath.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                AdaptivePair(spacing: 8) {
                    Text("Route").foregroundStyle(.primary)
                } trailing: {
                    HStack(spacing: 6) {
                        Text(relay.path.label).fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Route")
            .accessibilityValue(relay.path.label)
            Text("When on, this phone runs App Bridge actions from your Flipper. Auto tries the local Home Assistant webhook first, then falls back to the Sber cloud.")
                .settingsDescription()
        }
    }

    private var haBaseIsPinned: Bool {
        !relay.haBaseURL.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var haCard: some View {
        SectionCard(title: "Home Assistant", systemImage: "house.fill") {
            fieldRow("Home Assistant URL", text: $relay.haBaseURL, url: true, prompt: "Auto-discover")
            if !haBaseIsPinned, let host = haDiscovery.discoveredHost {
                Label("Auto-discovered \(host)", systemImage: "house.circle.fill")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("POST \(relay.effectiveHABase)/api/webhook/flipper_sber_relay_<cmd>")
                .font(.system(.footnote, design: .monospaced)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(haBaseIsPinned
                 ? "Clear the URL to find Home Assistant automatically with Bonjour."
                 : "Leave blank for Bonjour discovery or enter host:port to use a fixed address.")
                .settingsDescription()
            DisclosureGroup(isExpanded: $showState) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Optional. Enter a token from your Home Assistant profile and an entity ID. A test reading does not change the saved command.")
                        .settingsDescription()
                    Text("HA long-lived token").font(.footnote.weight(.medium)).accessibilityHidden(true)
                    SecureField("HA long-lived token", text: $relay.haToken)
                        .font(.system(.footnote, design: .monospaced))
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                    fieldRow("Entity ID", text: $relay.haEntityID, mono: true, prompt: "switch.example")
                    Button { Task { await relay.refreshState() } } label: {
                        Label("Test read state", systemImage: "arrow.clockwise")
                            .frame(minHeight: 44)
                    }
                    .disabled(relay.haToken.isEmpty || relay.haEntityID.isEmpty)
                }
                .padding(.top, 4)
            } label: {
                Text("Read HA state (diagnostic)")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .font(.subheadline)
        }
    }

    private var sberCard: some View {
        SectionCard(title: "Sber account", systemImage: "person.badge.key.fill",
                    accessory: AnyView(
                        StatusPill(text: relay.hasSberToken ? "Linked" : "Not linked",
                                   color: relay.hasSberToken ? Theme.success : Theme.accent,
                                   systemImage: relay.hasSberToken ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    )) {
            Button { showSberLogin = true } label: {
                Label(relay.hasSberToken ? "Re-login with Sber" : "Log in with Sber",
                      systemImage: "person.badge.key.fill")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent)

            VStack(alignment: .leading, spacing: 6) {
                fieldRow("Sber relay device ID", text: $relay.deviceID, mono: true)
                    .accessibilityIdentifier("relay-device-id")
                RelayDeviceIDHint(value: relay.deviceID)
            }

            if relay.hasSberToken {
                Button(role: .destructive) { relay.clearSberToken() } label: {
                    Text("Clear token").frame(minHeight: 44)
                }
            }

            DisclosureGroup(isExpanded: $showManualToken) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The `token` object from Home Assistant’s sberdevices config entry.")
                        .settingsDescription()
                    TextEditor(text: $sberTokenInput)
                        .frame(minHeight: 70)
                        .font(.system(.footnote, design: .monospaced))
                        .accessibilityLabel("Sber token")
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                    Button {
                        relay.importSberToken(sberTokenInput); sberTokenInput = ""
                    } label: {
                        Label("Import token", systemImage: "key.fill").frame(minHeight: 44)
                    }
                    .disabled(sberTokenInput.isEmpty)
                }
                .padding(.top, 4)
            } label: {
                Text("Paste token manually")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .font(.subheadline)
        }
    }

    /// Recent failures are worth surfacing without a tap; a clean run of successes isn't.
    private var activityNeedsAttention: Bool { relay.log.prefix(3).contains { !$0.ok } }

    private var activityCard: some View {
        CollapsibleCard(title: "Activity", systemImage: "list.bullet.rectangle",
                        accessory: AnyView(activityAccessory),
                        startExpanded: activityNeedsAttention) {
            if relay.log.isEmpty {
                Text("Waiting for Flipper events…").foregroundStyle(.secondary).font(.caption)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(relay.log) { e in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: e.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(e.ok ? Theme.success : Theme.danger).font(.caption)
                                .accessibilityLabel(e.ok ? "Success" : "Issue")
                            VStack(alignment: .leading, spacing: 1) {
                                Text(RelayPresentation.activityMessage(e.text, succeeded: e.ok))
                                    .font(.footnote)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(e.time, style: .time).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private var activityAccessory: some View {
        if !relay.log.isEmpty {
            Text("\(relay.log.count)").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var developerCard: some View {
        CollapsibleCard(title: "Developer", systemImage: "hammer.fill") {
            VStack(spacing: 10) {
                fieldRow("app_id", text: $vm.customAppID, mono: true)
                fieldRow("command", text: $vm.customCommand, mono: true)
                fieldRow("payload (optional)", text: $vm.customPayload, mono: true)
                Button {
                    vm.send(appID: vm.customAppID, command: vm.customCommand, payload: vm.customPayload)
                } label: { Label("Send raw frame", systemImage: "paperplane.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                    .disabled(ble.state != .ready || vm.customAppID.isEmpty || vm.customCommand.isEmpty)
            }
        }
    }

    private func fieldRow(_ title: String, text: Binding<String>, mono: Bool = false,
                          url: Bool = false, prompt: String = "") -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            TextField(title, text: text, prompt: Text(prompt))
                .font(mono ? .system(.footnote, design: .monospaced) : .body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(url ? .URL : .default)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel(Text(title))
        }
    }
}
