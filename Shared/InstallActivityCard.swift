import SwiftUI

public struct InstallActivityStatusIcon: View {
    public let state: InstallActivityAttributes.ContentState
    public init(state: InstallActivityAttributes.ContentState) { self.state = state }

    public var body: some View {
        Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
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
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Progress total is not available")
            } else {
                ProgressView(value: state.phase == .succeeded ? 1 : state.fraction)
                    .tint(state.phase == .succeeded ? .green : .orange)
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
                InstallActivityStatusIcon(state: state)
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
