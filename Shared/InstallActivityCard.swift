import SwiftUI

public extension InstallActivityAttributes.ContentState {
    /// Compact and minimal islands have room for symbols, not spoken status.
    func islandAccessibilityLabel(title: String, isStale: Bool) -> String {
        let status: String
        switch phase {
        case .running where isStale:
            status = "Waiting for TumoCompanion"
        case .running:
            let progress = display.isIndeterminate ? "Total not available" : progressText
            status = "\(stageTitle), \(progress)"
        case .completedWithIssues:
            status = "Completed with issues"
        case .succeeded, .failed, .stopped:
            status = progressText
        }
        return title.isEmpty ? status : "\(title), \(status)"
    }
}

public struct InstallActivityStatusIcon: View {
    public let state: InstallActivityAttributes.ContentState
    public init(state: InstallActivityAttributes.ContentState) { self.state = state }

    public var body: some View {
        Image(systemName: symbol).foregroundStyle(color)
    }

    private var symbol: String {
        switch state.phase {
        case .running:
            switch state.stage {
            case .verifying: return "checkmark.magnifyingglass"
            case .staging, .installing: return "arrow.down.doc"
            case .cleaning: return "arrow.triangle.2.circlepath"
            default: return "square.and.arrow.down"
            }
        case .succeeded: return "checkmark.circle.fill"
        case .completedWithIssues: return "exclamationmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .stopped: return "stop.circle.fill"
        }
    }

    private var color: Color {
        switch state.phase {
        case .succeeded: return .green
        case .failed: return .red
        default: return .orange
        }
    }
}

/// Shared by the actual widget and its offline visual tests; not a replacement mock.
public struct InstallActivityProgressBody: View {
    public let state: InstallActivityAttributes.ContentState
    public let isStale: Bool
    public init(state: InstallActivityAttributes.ContentState, isStale: Bool = false) {
        self.state = state
        self.isStale = isStale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(state.stageTitle).font(.caption).fontWeight(.medium)
                Spacer(minLength: 4)
                if let counter = state.display.counter {
                    Text(counter).font(.caption2).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            if state.phase == .running && state.display.isIndeterminate {
                HStack(spacing: 6) {
                    Image(systemName: "ellipsis")
                    Text("Total not available").font(.caption2)
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("Progress total is not available")
            } else {
                // Pure SwiftUI geometry is also rendered by WidgetKit snapshots.
                // It does not depend on a UIKit-backed progress-view proxy.
                GeometryReader { bounds in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.secondary.opacity(0.25))
                        Capsule().fill(state.phase == .succeeded ? Color.green : Color.orange)
                            .frame(width: bounds.size.width * (state.phase == .succeeded ? 1 : state.fraction))
                    }
                }
                .frame(height: 4)
                .accessibilityLabel("Progress")
                .accessibilityValue(state.progressText)
            }
            Text(isStale && state.phase == .running ? "Waiting for TumoCompanion…" : state.detail)
                .font(.caption2)
                .foregroundStyle(isStale ? Color.orange : Color.secondary)
                .lineLimit(1).truncationMode(.middle)
        }
    }
}

public struct InstallActivityCard: View {
    public let title: String
    public let state: InstallActivityAttributes.ContentState
    public let isStale: Bool

    public init(title: String, state: InstallActivityAttributes.ContentState, isStale: Bool = false) {
        self.title = title
        self.state = state
        self.isStale = isStale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                InstallActivityStatusIcon(state: state).accessibilityHidden(true)
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(state.progressText).font(.subheadline).fontWeight(.semibold)
                    .monospacedDigit().fixedSize(horizontal: true, vertical: false)
            }
            InstallActivityProgressBody(state: state, isStale: isStale)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}
