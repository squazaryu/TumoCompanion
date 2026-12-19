import ActivityKit
import SwiftUI
import UnleashedShared
import WidgetKit

@main
struct UnleashedWidgetsBundle: WidgetBundle {
    var body: some Widget {
        InstallLiveActivity()
    }
}

private let accent = Color.orange

/// The extension intentionally contains no Home Screen widgets. WidgetKit remains
/// because ActivityKit renders Lock Screen and Dynamic Island Live Activities through
/// an ActivityConfiguration hosted by a widget extension.
struct InstallLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: InstallActivityAttributes.self) { context in
            InstallActivityCard(title: context.attributes.title, state: context.state, isStale: context.isStale)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.black.opacity(0.72))
                .activitySystemActionForegroundColor(accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    InstallActivityStatusIcon(state: context.state)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.progressText)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(context.attributes.title)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                        InstallActivityProgressBody(state: context.state, isStale: context.isStale)
                    }
                }
            } compactLeading: {
                InstallActivityStatusIcon(state: context.state)
                    .accessibilityHidden(true)
            } compactTrailing: {
                Text(context.isStale && context.state.phase == .running ? "…" : context.state.compactProgressText)
                    .font(.caption2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .accessibilityLabel(context.state.islandAccessibilityLabel(
                        title: context.attributes.title, isStale: context.isStale
                    ))
            } minimal: {
                InstallActivityStatusIcon(state: context.state)
                    .accessibilityLabel(context.state.islandAccessibilityLabel(
                        title: context.attributes.title, isStale: context.isStale
                    ))
            }
            .keylineTint(accent)
        }
    }

}
