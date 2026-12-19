import SwiftUI
import UIKit

struct PersonalizationSettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var currentIcon = UIApplication.shared.alternateIconName
    @State private var iconError: String?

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

            if UIApplication.shared.supportsAlternateIcons {
                SectionCard(title: "App icon", systemImage: "app.badge") {
                    ForEach(AppIconOption.allCases) { option in
                        Button { setIcon(option) } label: {
                            HStack(spacing: 12) {
                                iconPreview(option)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.label).foregroundStyle(.primary)
                                    if option == .purple || option == .mono {
                                        Text("Transparent for iOS Clear mode").settingsDescription()
                                    }
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if currentIcon == option.alternateName {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Theme.accent)
                                        .accessibilityHidden(true)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("\(option.label) app icon"))
                        .accessibilityAddTraits(currentIcon == option.alternateName ? .isSelected : [])
                        if option != AppIconOption.allCases.last { Divider().opacity(0.4) }
                    }
                    Text("Choose the base icon here. Your Home Screen settings control its Light, Dark, Tinted or Clear appearance.")
                        .settingsDescription()
                    if let iconError {
                        Label(iconError, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .navigationTitle("Personalization")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var themePicker: some View {
        Picker("Theme", selection: $settings.appearance) {
            ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
        }
    }

    @ViewBuilder
    private func iconPreview(_ option: AppIconOption) -> some View {
        if let image = UIImage(named: option.assetName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.18)))
        } else {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(option.swatch)
                .frame(width: 46, height: 46)
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.18)))
        }
    }

    private func setIcon(_ option: AppIconOption) {
        guard currentIcon != option.alternateName else { return }
        UIApplication.shared.setAlternateIconName(option.alternateName) { error in
            DispatchQueue.main.async {
                if let error {
                    iconError = error.localizedDescription
                } else {
                    iconError = nil
                    currentIcon = option.alternateName
                }
            }
        }
    }
}
