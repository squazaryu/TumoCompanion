import SwiftUI
import UIKit

/// Shared surfaces and semantic colors for the companion and its catalogs.
enum Theme {
    /// System orange is intentionally bright for dark surfaces, but its 2.2:1
    /// contrast against white makes small labels look washed out in light mode.
    /// Keep the familiar orange at night and use a deeper companion orange on
    /// light surfaces so icons, links, and compact status text remain legible.
    static let accent = adaptiveColor(
        light: UIColor(red: 0.68, green: 0.26, blue: 0.00, alpha: 1),
        dark: .systemOrange
    )
    static let warning = accent
    static let success = adaptiveColor(
        light: UIColor(red: 0.06, green: 0.45, blue: 0.18, alpha: 1),
        dark: .systemGreen
    )
    static let danger = adaptiveColor(
        light: UIColor(red: 0.76, green: 0.08, blue: 0.12, alpha: 1),
        dark: .systemRed
    )
    static let info = adaptiveColor(
        light: UIColor(red: 0.00, green: 0.36, blue: 0.76, alpha: 1),
        dark: .systemBlue
    )
    static let caution = adaptiveColor(
        light: UIColor(red: 0.52, green: 0.38, blue: 0.00, alpha: 1),
        dark: .systemYellow
    )
    static let purple = adaptiveColor(
        light: UIColor(red: 0.42, green: 0.20, blue: 0.70, alpha: 1),
        dark: .systemPurple
    )
    static let indigo = adaptiveColor(
        light: UIColor(red: 0.27, green: 0.27, blue: 0.67, alpha: 1),
        dark: .systemIndigo
    )
    static let teal = adaptiveColor(
        light: UIColor(red: 0.00, green: 0.43, blue: 0.48, alpha: 1),
        dark: .systemTeal
    )
    static let cyan = adaptiveColor(
        light: UIColor(red: 0.00, green: 0.43, blue: 0.56, alpha: 1),
        dark: .systemCyan
    )
    static let mint = adaptiveColor(
        light: UIColor(red: 0.10, green: 0.46, blue: 0.32, alpha: 1),
        dark: .systemMint
    )
    static let pink = adaptiveColor(
        light: UIColor(red: 0.68, green: 0.15, blue: 0.42, alpha: 1),
        dark: .systemPink
    )
    static let cardRadius: CGFloat = 18
    static let secondaryText = adaptiveColor(
        light: UIColor(white: 0.345, alpha: 1),
        dark: UIColor(white: 0.74, alpha: 1)
    )
    static let cardSpacing: CGFloat = 14
    static let pagePadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 10

    private static func adaptiveColor(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

/// An opaque grouped surface keeps text predictable over bright and dark
/// backgrounds. Shadow only the shape, never the labels or control glyphs.
struct CardBackground: ViewModifier {
    var tint: Color? = nil
    var padding: CGFloat = 16
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                shape.fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.035), radius: 5, y: 2)
            }
            .overlay {
                shape.strokeBorder((tint ?? Color.primary).opacity(contrast == .increased ? 0.4 : 0.085), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func card(tint: Color? = nil, padding: CGFloat = 16) -> some View {
        modifier(CardBackground(tint: tint, padding: padding))
    }
}

/// Keep related values on the same line only when both fit at their natural
/// width. A long value or larger text flows below its label without truncation.
struct AdaptivePair<Leading: View, Trailing: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) {
                leading.fixedSize(horizontal: true, vertical: true)
                Spacer(minLength: 0)
                trailing.fixedSize(horizontal: true, vertical: true)
            }
            VStack(alignment: .leading, spacing: spacing) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Shared visual hierarchy for both static and disclosure headings. The
/// accessory may be a live control, so keep it independent of the title.
struct CardHeading: View {
    let title: String
    let systemImage: String?
    let accessory: AnyView?

    var body: some View {
        AdaptivePair(spacing: 6) {
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
                Text(title.uppercased())
                    .tracking(0.45)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .font(.caption.weight(.bold))
        } trailing: {
            if let accessory { accessory }
        }
        .multilineTextAlignment(.leading)
    }
}

/// A titled card: small uppercase header + optional icon, content below.
struct SectionCard<Content: View>: View {
    let title: String
    var systemImage: String? = nil
    var accessory: AnyView? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeading(title: title, systemImage: systemImage, accessory: accessory)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Compact status chip: colored dot/icon + label on a tinted capsule.
struct StatusPill: View {
    let text: String
    var color: Color = .secondary
    var systemImage: String? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2).accessibilityHidden(true)
            } else {
                Circle().fill(color).frame(width: 7, height: 7)
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(color.opacity(colorScheme == .light ? 0.09 : 0.12), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(color.opacity(colorScheme == .light ? 0.18 : 0.10), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A pill-style action button used for quick controls (On / Off / Toggle).
struct PillButton: View {
    let title: String
    var systemImage: String? = nil
    var role: ButtonRole? = nil
    var tint: Color = Theme.accent
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title).fontWeight(.semibold).foregroundStyle(Color.primary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            tint.opacity(colorScheme == .light ? 0.10 : 0.13),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(colorScheme == .light ? 0.18 : 0.10), lineWidth: 1)
        }
        .foregroundStyle(tint)
    }
}

/// Compact, in-context confirmation for routine actions that do not warrant a
/// blocking system alert. Destructive file deletion and data restoration should
/// continue to use explicit system confirmation.
struct InlineActionConfirmationRow: View {
    let title: String
    var detail: String? = nil
    var systemImage: String = "checkmark.shield.fill"
    var iconColor: Color = Theme.success
    var tint: Color = Theme.accent
    var confirmTitle: String
    var confirmSystemImage: String? = nil
    var confirmRole: ButtonRole? = nil
    var accessibilityIdentifier: String
    var cancelAccessibilityLabel: String = "Cancel action"
    var confirmAccessibilityLabel: String
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        AdaptivePair(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: systemImage)
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).fontWeight(.semibold)
                    if let detail, !detail.isEmpty {
                        Text(detail).foregroundStyle(Theme.secondaryText)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
            .accessibilityElement(children: .combine)
        } trailing: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { actions }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.25), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder private var actions: some View {
        Button(action: onCancel) {
            Text("Cancel")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(cancelAccessibilityLabel)

        Button(role: confirmRole, action: onConfirm) {
            HStack(spacing: 5) {
                if let confirmSystemImage { Image(systemName: confirmSystemImage) }
                Text(confirmTitle)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minWidth: 44, minHeight: 44)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(confirmAccessibilityLabel)
    }
}

/// Scrollable container with consistent card spacing and grouped background.
struct CardScroll<Content: View>: View {
    private let refreshAction: (() async -> Void)?
    @ViewBuilder var content: Content

    init(refreshAction: (() async -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.refreshAction = refreshAction
        self.content = content()
    }

    var body: some View {
        Group {
            if let refreshAction {
                scrollContent
                    .scrollBounceBehavior(.always, axes: .vertical)
                    .refreshable { await refreshAction() }
            } else {
                scrollContent
            }
        }
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(spacing: Theme.cardSpacing) { content }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.vertical, Theme.pagePadding)
        }
        .scrollIndicators(.hidden)
        .background(Color(.systemGroupedBackground))
    }
}

enum BottomFolderMetrics {
    /// Scroll clearance for the collapsed control. The panel itself uses the
    /// actual measured button, including any wrapped title or summary.
    static func reservedHeight(for size: DynamicTypeSize) -> CGFloat {
        if size.isAccessibilitySize { return 114 }
        return size >= .xxLarge ? 76 : 60
    }
}

/// A bottom folder tab used for secondary controls on a detail screen.
///
/// The tab remains anchored above the app's tab bar while the panel slides up
/// over the page. Keeping the panel outside the page scroll view makes the
/// interaction consistent with Home → Tools and prevents long secondary
/// content from changing the primary screen's layout.
struct BottomFolderDrawer<Panel: View>: View {
    @Binding private var isExpanded: Bool
    private let title: String
    private let summary: String?
    private let systemImage: String
    private let accessibilityIdentifier: String
    private let panel: Panel
    private let panelHeight: CGFloat?
    private let maxPanelHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var measuredPanelHeight: CGFloat = 0
    @State private var tabHeight: CGFloat = 44

    init(
        isExpanded: Binding<Bool>,
        title: String,
        summary: String? = nil,
        systemImage: String = "folder.fill",
        accessibilityIdentifier: String,
        panelHeight: CGFloat? = nil,
        maxPanelHeight: CGFloat = 520,
        @ViewBuilder panel: () -> Panel
    ) {
        _isExpanded = isExpanded
        self.title = title
        self.summary = summary
        self.systemImage = systemImage
        self.accessibilityIdentifier = accessibilityIdentifier
        self.panelHeight = panelHeight
        self.maxPanelHeight = maxPanelHeight
        self.panel = panel()
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                if isExpanded {
                    Color.black.opacity(0.16)
                        .ignoresSafeArea()
                        .onTapGesture { close() }
                        .transition(.opacity)
                        .zIndex(0)

                    ScrollView {
                        drawerPanelContent
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxWidth: .infinity)
                    .frame(height: resolvedPanelHeight(availableHeight: proxy.size.height))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, tabHeight + 16)
                    .accessibilityIdentifier("\(accessibilityIdentifier)-panel")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(1)
                }

                Button(action: toggle) {
                    HStack(spacing: 7) {
                        Image(systemName: systemImage)
                            .font(.caption2.weight(.bold))
                        tabLabel
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Theme.accent.opacity(0.25), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
                }
                .buttonStyle(.plain)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabHeight = ceil($0) }
                .accessibilityIdentifier(accessibilityIdentifier)
                .accessibilityLabel(title)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                .accessibilityHint(summary ?? "")
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 8)
                .zIndex(2)
            }
            .frame(
                width: proxy.size.width,
                height: proxy.size.height,
                alignment: .bottom
            )
            .onPreferenceChange(BottomFolderDrawerHeightKey.self, perform: updateMeasuredHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: isExpanded)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: measuredPanelHeight)
        .zIndex(10)
    }

    private var tabLabel: some View {
        AdaptivePair(spacing: 3) {
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(0.45)
        } trailing: {
            if let summary, !summary.isEmpty {
                Text(summary)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
            }
        }
        .multilineTextAlignment(.leading)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var drawerPanelContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 38, height: 4)
                .frame(maxWidth: .infinity)
            panel
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: BottomFolderDrawerHeightKey.self,
                    value: proxy.size.height
                )
            }
        }
    }

    private func resolvedPanelHeight(availableHeight: CGFloat) -> CGFloat {
        // `panelHeight` is only the first-frame estimate. Once rendered, use
        // the content's actual intrinsic height. This keeps short drawers
        // compact, lets medium drawers grow, and caps long lists against both
        // the caller's limit and the current viewport.
        let target = measuredPanelHeight > 0
            ? measuredPanelHeight
            : (panelHeight ?? maxPanelHeight)
        let viewportLimit = max(0, availableHeight - tabHeight - 26)
        return min(max(target, 96), min(maxPanelHeight, viewportLimit))
    }

    private func updateMeasuredHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0 else {
            if !isExpanded {
                measuredPanelHeight = 0
            }
            return
        }
        let rounded = ceil(height)
        if abs(measuredPanelHeight - rounded) > 0.5 {
            measuredPanelHeight = rounded
        }
    }

    private func toggle() {
        isExpanded.toggle()
    }

    private func close() {
        isExpanded = false
    }
}

private struct BottomFolderDrawerHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
