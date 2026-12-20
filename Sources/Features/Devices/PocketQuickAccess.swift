import SwiftUI

struct LiveDeckToolsQuickAccessCard: View {
    let tools: [HomeToolSpec]
    let layout: DashboardLayout
    let onNavigate: (HomeTileID) -> Void
    let onOpenTools: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 15

    init(tools: [HomeToolSpec], layout: DashboardLayout,
         onNavigate: @escaping (HomeTileID) -> Void, onOpenTools: @escaping () -> Void = {}) {
        self.tools = tools
        self.layout = layout
        self.onNavigate = onNavigate
        self.onOpenTools = onOpenTools
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Quick Access")
                    .font(.title3.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                LiveDeckToolsButton(count: HomeToolCatalog.all.count - tools.count, action: onOpenTools)
            }
            .frame(height: layout.sectionHeight)

            if tools.isEmpty {
                Text("Pin tools in Settings → Home dashboard.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(height: layout.toolHeight)
            } else {
                let columns = layout.toolColumns
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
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
        .overlay(alignment: .top) { Divider() }
    }

    private func toolButton(_ tool: HomeToolSpec) -> some View {
        let height = layout.toolHeight
        let iconHeight = layout.iconTools ? 29 : min(43, floor(height * 0.45))
        return Button { onNavigate(tool.id) } label: {
            VStack(spacing: height < 70 ? 3 : 6) {
                PocketToolIcon(tool: tool, height: iconHeight)
                if !layout.iconTools {
                    Text(tool.title)
                        .font(.system(size: min(labelSize, height < 70 ? 13 : 18), weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .padding(.horizontal, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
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
            HStack(spacing: 5) {
                Image(systemName: "folder")
                Text("Tools")
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .fixedSize()
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tools")
        .accessibilityValue("\(count) available, collapsed")
    }
}

/// Fit both tall pins and wide waveforms without changing the label baseline.
private struct PocketToolIcon: View {
    let tool: HomeToolSpec
    let height: CGFloat

    private var image: Image {
        switch tool.id {
        case .fieldServices: return Image("PocketFieldServices")
        case .fieldReports: return Image("PocketFieldReports")
        case .fieldKit: return Image("PocketFieldKit")
        case .wifi: return Image("PocketWiFiSurvey")
        case .airadar: return Image("PocketAIRadar")
        case .spectrum: return Image("PocketSpectrum")
        case .relay: return Image("PocketRelay")
        case .tumonet: return Image("PocketTumoNet")
        case .remotes: return Image("PocketRemotes")
        case .media: return Image("PocketMedia")
        default: return Image(systemName: tool.systemImage)
        }
    }

    var body: some View {
        image
            .renderingMode(.original)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: floor(height * 1.45), height: height)
            .accessibilityHidden(true)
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
                Label("More Tools", systemImage: "folder")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text("\(tools.count) available")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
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
                            HStack(spacing: 6) {
                                PocketToolIcon(tool: tool, height: 24)
                                Text(tool.title)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: wide ? 44 : 56)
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
