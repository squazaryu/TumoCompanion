import SwiftUI

enum AppIconOption: String, CaseIterable, Identifiable {
    case primary, tide, classicLight, classicDark, clearLight, clearDark

    var id: String { rawValue }
    var isFeatured: Bool { self == .primary || self == .tide }

    var label: String {
        switch self {
        case .primary: return "Dolphin"
        case .tide: return "Tide"
        case .classicLight: return "Classic Light"
        case .classicDark: return "Classic Dark"
        case .clearLight: return "Clear · Light"
        case .clearDark: return "Clear · Dark"
        }
    }

    /// UIKit uses nil for the primary icon. Keep the legacy names for existing selections.
    var alternateName: String? {
        switch self {
        case .primary: return nil
        case .tide: return "AppIcon-Tide"
        case .classicLight: return "AppIcon-Dolphin"
        case .classicDark: return "AppIcon-Green"
        case .clearLight: return "AppIcon-Purple"
        case .clearDark: return "AppIcon-Mono"
        }
    }

    var assetName: String {
        switch self {
        case .primary: return "PocketDolphinPreview"
        case .tide: return "PocketTidePreview"
        case .classicLight: return "PocketClassicLightPreview"
        case .classicDark: return "PocketClassicDarkPreview"
        case .clearLight: return "PocketClearLightPreview"
        case .clearDark: return "PocketClearDarkPreview"
        }
    }

    var swatch: Color {
        switch self {
        case .primary, .tide, .classicLight: return Theme.accent
        case .classicDark: return Color(white: 0.12)
        case .clearLight: return Color(white: 0.88)
        case .clearDark: return Color(white: 0.22)
        }
    }

    func changeError(actualName: String?, error: Error?) -> String? {
        if let error { return "Couldn’t set \(label). \(error.localizedDescription)" }
        guard actualName == alternateName else {
            let active = Self.allCases.first { $0.alternateName == actualName }?.label ?? "another icon"
            return "iOS still reports \(active) instead of \(label). Check the Home Screen, then return here to refresh."
        }
        return nil
    }
}

/// Keep identifiers independent of copy, localization and the selected theme.
struct SettingsCategoryRow<Destination: View>: View {
    let identifier: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            SettingsCategoryLabel(title: title, subtitle: subtitle, systemImage: systemImage, tint: tint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(subtitle))
        .accessibilityIdentifier(identifier)
    }
}

struct SettingsCategoryLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: systemImage)
                    .resizable().scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct SettingsHeroCard: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var connection: ConnectionMonitor
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TumoCompanion")
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            AdaptivePair(spacing: 8) {
                StatusPill(text: connectionLabel, color: connectionColor, systemImage: connectionIcon)
                    .accessibilityLabel("Connection: \(connectionLabel)")
            } trailing: {
                StatusPill(text: settings.appearance.label, color: .secondary, systemImage: "circle.lefthalf.filled")
                    .accessibilityLabel("Theme: \(settings.appearance.label)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: connectionColor)
    }

    private var connectionLabel: String {
        switch ble.state {
        case .ready: return connection.status.title
        case .connected, .connecting: return "Connecting"
        case .scanning: return "Scanning"
        case .poweredOff: return "Bluetooth off"
        case .unauthorized: return "Bluetooth denied"
        default: return "No Flipper"
        }
    }

    private var connectionColor: Color {
        switch ble.state {
        case .ready: return connection.status.color
        case .connected, .connecting, .scanning: return Theme.warning
        case .poweredOff, .unauthorized: return Theme.danger
        default: return .secondary
        }
    }

    private var connectionIcon: String {
        switch ble.state {
        case .ready: return connection.status == .ready ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right"
        case .scanning: return "dot.radiowaves.left.and.right"
        default: return "antenna.radiowaves.left.and.right"
        }
    }
}

extension View {
    func settingsDescription() -> some View {
        font(.footnote)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
