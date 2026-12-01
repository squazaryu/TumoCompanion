import ActivityKit
import Foundation

/// Shared between the app and the widget extension (same type, same module) so
/// ActivityKit can match the requested Activity to the widget's configuration.
public struct InstallActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public enum Phase: String, Codable, Hashable {
            case running
            case succeeded
            case completedWithIssues
            case failed
            case stopped
        }

        public var current: Int
        public var total: Int
        public var detail: String
        public var phase: Phase
        // Optional for activities encoded by older app versions. Legacy counters
        // are treated as opaque work, never guessed to be files or bytes.
        public var unit: InstallProgressUnit?
        public var stage: InstallProgressStage?

        public init(
            current: Int, total: Int, detail: String, phase: Phase,
            unit: InstallProgressUnit = .work, stage: InstallProgressStage = .installing
        ) {
            self.current = max(0, current)
            self.total = max(0, total)
            self.detail = detail
            self.phase = phase
            self.unit = unit
            self.stage = stage
        }

        public var display: InstallProgressDisplay {
            InstallProgressDisplay(current: current, total: total, unit: unit ?? .work)
        }

        public var stageTitle: String { stage?.title ?? "Working" }

        public var fraction: Double {
            display.fraction
        }

        public var progressText: String {
            switch phase {
            case .running:
                return display.percentage
            case .succeeded:
                return "Done"
            case .completedWithIssues:
                return "Issues"
            case .failed:
                return "Failed"
            case .stopped:
                return "Stopped"
            }
        }

        public var compactProgressText: String {
            switch phase {
            case .running:
                return display.percentage
            case .succeeded:
                return "✓"
            case .completedWithIssues:
                return "!"
            case .failed:
                return "!"
            case .stopped:
                return "■"
            }
        }
    }

    public var title: String
    public init(title: String) { self.title = title }
}
