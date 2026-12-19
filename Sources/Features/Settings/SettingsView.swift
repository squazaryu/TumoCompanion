import SwiftUI
import UIKit

/// Applies the chosen interface style directly to the host UIWindow. Doing this at the
/// window level keeps the tab bar metrics stable when the user forces Light or Dark.
struct WindowStyleApplier: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        apply(uiView.window, style: style)
        // The first update can happen before the representable is attached to a window.
        DispatchQueue.main.async { apply(uiView.window, style: style) }
    }

    private func apply(_ window: UIWindow?, style: UIUserInterfaceStyle) {
        if let window {
            window.overrideUserInterfaceStyle = style
            return
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

struct SettingsView: View {
    var body: some View {
        CardScroll {
            SettingsHeroCard()

            VStack(spacing: 0) {
                SettingsCategoryRow(
                    identifier: "settings-personalization", title: "Personalization",
                    subtitle: "Theme, app icon and Dolphin Gallery",
                    systemImage: "paintbrush.pointed", tint: Theme.accent
                ) { PersonalizationSettingsView() }
                Divider()
                SettingsCategoryRow(
                    identifier: "settings-home-dashboard", title: "Home dashboard",
                    subtitle: "Quick Access and More Tools",
                    systemImage: "square.grid.2x2", tint: Theme.purple
                ) { CustomizeHomeView() }
            }
            .card(padding: 0)

            VStack(spacing: 0) {
                SettingsCategoryRow(
                    identifier: "settings-flipper-desktop", title: "Flipper desktop",
                    subtitle: "Panels, startup page and auto-switching",
                    systemImage: "rectangle.split.3x1", tint: Theme.accent
                ) { FlipperPanelSettingsView() }
                Divider()
                SettingsCategoryRow(
                    identifier: "settings-connectivity", title: "Connectivity",
                    subtitle: "Bluetooth, iPhone services and Claude Buddy",
                    systemImage: "antenna.radiowaves.left.and.right", tint: Theme.info
                ) { ConnectivitySettingsView() }
                Divider()
                SettingsCategoryRow(
                    identifier: "settings-automation", title: "Automation",
                    subtitle: "Update notifications and background checks",
                    systemImage: "bolt.badge.clock", tint: Theme.success
                ) { AutomationSettingsView() }
            }
            .card(padding: 0)

            VStack(spacing: 0) {
                SettingsCategoryRow(
                    identifier: "settings-developer", title: "Developer",
                    subtitle: "GitHub access, console and diagnostics",
                    systemImage: "wrench.and.screwdriver", tint: Theme.indigo
                ) { DeveloperSettingsView() }
                Divider()
                SettingsCategoryRow(
                    identifier: "settings-about", title: "About",
                    subtitle: "Version, App Bridge and intro",
                    systemImage: "info.circle", tint: .secondary
                ) { AboutSettingsView() }
            }
            .card(padding: 0)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
