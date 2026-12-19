import SwiftUI

/// Configure the current Home dashboard model.
///
/// The console actions are fixed so the device card stays predictable. Only
/// the Tools Quick Access set is user-editable; all other tools remain in the
/// More Tools drawer automatically.
struct CustomizeHomeView: View {
    @ObservedObject private var layout = HomeLayoutStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let consoleActions: [HomeTileID] = [.info, .files, .apps, .backup]

    private var availableTools: [HomeToolSpec] {
        layout.toolCandidates.filter { !layout.isToolQuickAccess($0.id) }
    }

    var body: some View {
        List {
            Section {
                ForEach(consoleActions) { tile in
                    AdaptivePair {
                        HStack(spacing: 12) {
                            icon(tile.systemImage, .secondary)
                            Text(tile.title)
                        }
                    } trailing: {
                        Text("Always available")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Label("Flipper Console", systemImage: "rectangle.on.rectangle")
            } footer: {
                Text("These four actions always stay beside the Flipper screen.")
            }

            Section {
                if layout.toolsQuickAccessTiles.isEmpty {
                    Text("Nothing selected — add up to six tools below.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(layout.toolsQuickAccessTiles) { tool in
                        HStack(spacing: 12) {
                            icon(tool.systemImage, tool.tint)
                            Text(tool.title)
                            Spacer()
                            Button {
                                withAnimation(reduceMotion ? nil : .default) { layout.toggleToolQuickAccess(tool.id) }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(tool.title) from Quick Access")
                        }
                    }
                    .onMove { layout.reorderToolQuickAccess(from: $0, to: $1) }
                }
            } header: {
                Label("Quick Access", systemImage: "square.grid.3x2")
            } footer: {
                Text("Pin up to six tools on Home. Tap Edit to reorder them, or remove one to free a spot.")
            }

            Section {
                AdaptivePair {
                    HStack(spacing: 12) {
                        icon("folder", Theme.accent)
                        Text("More Tools")
                    }
                } trailing: {
                    Text("\(availableTools.count) available")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                ForEach(availableTools) { tool in
                    Button {
                        withAnimation(reduceMotion ? nil : .default) { layout.toggleToolQuickAccess(tool.id) }
                    } label: {
                        HStack(spacing: 12) {
                            icon(tool.systemImage, tool.tint)
                            Text("Add \(tool.title)")
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(layout.canAddToolQuickAccess(tool.id) ? Theme.accent : Color.secondary.opacity(0.45))
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!layout.canAddToolQuickAccess(tool.id))
                }
            } header: {
                Label("Drawer", systemImage: "folder")
            } footer: {
                Text("These tools open from Tools on Home. Adding one moves it to Quick Access.")
            }
        }
        .navigationTitle("Home Layout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { layout.resetToolsQuickAccess() } label: {
                        Label("Reset Quick Access", systemImage: "arrow.counterclockwise")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Home layout options")
            }
        }
    }

    private func icon(_ name: String, _ tint: Color) -> some View {
        Image(systemName: name)
            .foregroundStyle(tint)
            .frame(width: 28, alignment: .center)
    }
}
