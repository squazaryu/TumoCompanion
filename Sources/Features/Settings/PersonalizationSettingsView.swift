import SwiftUI
import UIKit

struct PersonalizationSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingIcon: AppIconOption?
    @State private var currentIcon = UIApplication.shared.alternateIconName
    @State private var iconError: (option: AppIconOption, message: String)?

    var body: some View {
        CardScroll {
            SectionCard(title: "Dolphin", systemImage: "photo.on.rectangle.angled") {
                NavigationLink { DolphinGalleryView() } label: {
                    Label("Dolphin Gallery", systemImage: "rectangle.stack")
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }

            SectionCard(title: "Appearance", systemImage: "paintbrush") {
                if typeSize.isAccessibilitySize {
                    themePicker.pickerStyle(.menu).controlSize(.large)
                } else {
                    themePicker.pickerStyle(.segmented)
                }
            }

            SectionCard(title: "App icon", systemImage: "app.badge") {
                featuredLayout {
                    ForEach(AppIconOption.allCases.filter(\.isFeatured)) { option in
                        iconButton(option)
                    }
                }
                if !UIApplication.shared.supportsAlternateIcons {
                    Text("Changing app icons isn’t available on this device.")
                        .settingsDescription()
                        .accessibilityIdentifier("app-icon-unsupported")
                }
                if iconError?.option.isFeatured == true { errorMessage }
                Text("Your Home Screen settings control the Light, Dark, Tinted or Clear appearance.")
                    .settingsDescription()
            }

            SectionCard(title: "More icons", systemImage: "square.grid.2x2") {
                ForEach(AppIconOption.allCases.filter { !$0.isFeatured }) { option in
                    iconButton(option)
                    if iconError?.option == option { errorMessage }
                    if option != AppIconOption.allCases.last { Divider().opacity(0.4) }
                }
                Text("Clear icons use transparency for iOS Clear mode.")
                    .settingsDescription()
            }
        }
        .navigationTitle("Personalization")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { currentIcon = UIApplication.shared.alternateIconName }
        }
    }

    private var themePicker: some View {
        Picker("Theme", selection: $settings.appearance) {
            ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
        }
    }

    @ViewBuilder
    private var errorMessage: some View {
        if let iconError {
            Text(iconError.message)
                .font(.callout.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("app-icon-error")
        }
    }

    private var featuredLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func iconButton(_ option: AppIconOption) -> some View {
        let selected = currentIcon == option.alternateName
        let stacked = option.isFeatured || typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return Button { setIcon(option) } label: {
            layout {
                iconPreview(option)
                Text(option.label)
                    .font(option.isFeatured ? .headline : .body)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: stacked ? .center : .leading)
                if !option.isFeatured { indicator(option, selected: selected) }
            }
            .padding(.vertical, option.isFeatured ? 12 : 0)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if option.isFeatured {
                    let tile = RoundedRectangle(cornerRadius: 16, style: .continuous)
                    tile
                        .fill(selected ? Theme.accent.opacity(0.12) : Color.primary.opacity(0.05))
                        .overlay(tile.strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2))
                }
            }
            .overlay(alignment: .topTrailing) {
                if option.isFeatured { indicator(option, selected: selected).padding(8) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(option.label) app icon"))
        .accessibilityValue(pendingIcon == option ? Text("Changing…") : Text(""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("app-icon-\(option.id)")
        .disabled(pendingIcon != nil || !UIApplication.shared.supportsAlternateIcons)
    }

    @ViewBuilder
    private func indicator(_ option: AppIconOption, selected: Bool) -> some View {
        if pendingIcon == option {
            ProgressView().accessibilityHidden(true)
        } else if selected {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color(.systemBackground), Color.primary)
                .accessibilityHidden(true)
        }
    }

    private func iconPreview(_ option: AppIconOption) -> some View {
        let size: CGFloat = option.isFeatured ? 72 : 46
        let shape = RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
        return Group {
            if option.isFeatured {
                Image(option.assetName).resizable()
            } else if let image = UIImage(named: option.assetName) {
                Image(uiImage: image).resizable()
            } else {
                option.swatch
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.15)))
        .accessibilityHidden(true)
    }

    private func setIcon(_ option: AppIconOption) {
        let application = UIApplication.shared
        guard pendingIcon == nil, application.supportsAlternateIcons else { return }
        currentIcon = application.alternateIconName
        iconError = nil
        guard currentIcon != option.alternateName else { return }
        pendingIcon = option
        application.setAlternateIconName(option.alternateName) { error in
            DispatchQueue.main.async {
                currentIcon = UIApplication.shared.alternateIconName
                pendingIcon = nil
                if let message = option.changeError(actualName: currentIcon, error: error) {
                    iconError = (option, message)
                    UIAccessibility.post(notification: .announcement, argument: message)
                }
            }
        }
    }
}
