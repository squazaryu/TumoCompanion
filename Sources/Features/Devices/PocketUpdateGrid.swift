import SwiftUI

struct LiveDeckSourcesCard: View {
    @EnvironmentObject private var ble: FlipperBLE
    @EnvironmentObject private var updates: UpdatesCoordinator

    let onOpenCenter: () -> Void
    let onNavigate: (HomeTileID) -> Void
    let automationPreview: Bool
    let layout: DashboardLayout

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpenCenter) {
                HStack(spacing: 7) {
                    Text("Updates").font(.title3.bold())
                    Image(systemName: "chevron.forward").font(.subheadline.bold())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: layout.sectionHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Updates")
            .accessibilityIdentifier("updates-open-center")

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    source("Firmware", "cpu", firmwareStatus, .firmware, "firmware")
                    Divider().frame(height: layout.sourceHeight)
                    source("FW Packages", "shippingbox", packageStatus, .packages, "packages")
                }
                Divider()
                HStack(spacing: 0) {
                    source("Community Apps", "square.grid.2x2", communityStatus, .communityApps, "community")
                    Divider().frame(height: layout.sourceHeight)
                    source("ESP32", "memorychip", esp32Status, .esp32, "esp32")
                }
            }
        }
        .overlay(alignment: .top) { Divider() }
    }

    private func source(_ title: String, _ symbol: String, _ status: LiveDeckSourceStatus,
                        _ destination: HomeTileID, _ id: String) -> some View {
        Button { onNavigate(destination) } label: {
            LiveDeckSourceRow(title: title, status: status, systemImage: symbol, layout: layout)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(status.title)")
        .accessibilityIdentifier("updates-source-\(id)")
    }

    private var firmwareStatus: LiveDeckSourceStatus {
        if automationPreview {
            return .ready("Ready")
        }

        guard updates.firmware.hasBeenOpened else {
            return .waiting("On demand")
        }

        switch updates.firmware.phase {
        case .loading, .preparing, .verifying:
            return .loading(.init(kind: .checking))
        case .downloading(_, let fraction):
            return .loading(.init(kind: .downloading, progress: fraction))
        case .staging(_, _, let doneBytes, let totalBytes):
            let progress = totalBytes > 0 ? Double(doneBytes) / Double(totalBytes) : nil
            return .loading(.init(
                kind: .transferring,
                progress: progress,
                progressText: progress.map(Self.percentText)
            ))
        case .failed:
            return .attention("Retry")
        case .done:
            return .ready("Ready")
        case .idle, .ready:
            return ble.state == .ready ? .ready("Ready") : .waiting("Waiting")
        }
    }

    private var packageStatus: LiveDeckSourceStatus {
        switch updates.packages.phase {
        case .checking:
            return .loading(.init(kind: .checking))
        case .syncingCatalog:
            return .loading(.init(kind: .transferring, label: "Syncing catalog"))
        case .downloading:
            return .loading(.init(kind: .downloading))
        case .installing(let done, let total, let file):
            return .loading(packageActivity(done: done, total: total, file: file))
        case .cleaning(let done, let total, _):
            return .loading(.init(
                kind: .cleaning,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total),
                label: "Cleaning"
            ))
        case .failed:
            return .attention("Retry")
        case .done, .ready:
            return updates.packages.manifest != nil ? .ready("Ready") : .waiting("On demand")
        case .idle:
            return updates.packages.manifest != nil ? .ready("Ready") : .waiting("On demand")
        }
    }

    private var communityStatus: LiveDeckSourceStatus {
        switch updates.plugins.phase {
        case .fetching:
            return .loading(.init(kind: .checking))
        case .downloading:
            return .loading(.init(kind: .downloading))
        case .scanning(let done, let total):
            return .loading(.init(
                kind: .checking,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .installing(let done, let total):
            if let detail = updates.plugins.installDetail,
               detail.total > 0,
               detail.sent < detail.total {
                let progress = Double(detail.sent) / Double(detail.total)
                return .loading(.init(
                    kind: .transferring,
                    progress: progress,
                    progressText: Self.percentText(progress)
                ))
            }
            return .loading(.init(
                kind: .installing,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .cleaning(let done, let total):
            return .loading(.init(
                kind: .cleaning,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total),
                label: "Cleaning"
            ))
        case .verifying(let done, let total), .reviewingRoutes(let done, let total):
            return .loading(.init(
                kind: .checking,
                progress: Self.fraction(done: done, total: total),
                progressText: Self.countText(done: done, total: total)
            ))
        case .failed:
            return .attention("Retry")
        case .needsBaseline:
            return .attention("Review")
        case .done, .idle:
            if updates.plugins.validating { return .loading(.init(kind: .checking)) }
            if !updates.plugins.pendingProtectedReview.isEmpty ||
                updates.plugins.cleanupReviewCount > 0 || updates.plugins.uncheckedCleanupCount > 0 {
                return .attention("Review")
            }
            if !updates.plugins.updates.isEmpty { return .ready("Updates") }
            if updates.plugins.cleanupActionCount > 0 { return .attention("Clean Up") }
            if case .done = updates.plugins.phase { return .ready("Ready") }
            return .waiting("On demand")
        }
    }

    private var esp32Status: LiveDeckSourceStatus {
        let updater = updates.esp32
        if updater.busy {
            let status = updater.status?.lowercased() ?? ""
            let progressText = updater.progressText ?? updater.progress.map(Self.percentText)
            if status.contains("download") {
                return .loading(.init(
                    kind: .downloading,
                    progress: updater.progress,
                    progressText: progressText
                ))
            }
            if status.contains("writ") || status.contains("staging") || status.contains("upload") {
                return .loading(.init(
                    kind: .transferring,
                    progress: updater.progress,
                    progressText: progressText
                ))
            }
            return .loading(.init(kind: .checking))
        }
        if updater.manifestError != nil || (updater.latestTag == nil && updater.status != nil) {
            return .attention("Retry")
        }
        if updater.updateAvailable {
            return .ready("Updates")
        }
        if updater.latestTag != nil {
            return .ready("Ready")
        }
        return .waiting("On demand")
    }

    private func packageActivity(
        done: Int,
        total: Int,
        file: String
    ) -> LiveDeckSourceActivity {
        let lowercased = file.lowercased()
        let progress = Self.fraction(done: done, total: total)
        let count = Self.countText(done: done, total: total)

        if lowercased.hasPrefix("uploading") {
            let transferProgress = lowercased
                .split(separator: "·")
                .last
                .flatMap { token -> Double? in
                    let value = token.trimmingCharacters(in: .whitespaces)
                    guard value.hasSuffix("%"), let percent = Double(value.dropLast()) else { return nil }
                    return percent / 100
                }
            return .init(
                kind: .transferring,
                progress: transferProgress ?? progress,
                progressText: transferProgress.map(Self.percentText) ?? count
            )
        }
        if lowercased.hasPrefix("verifying") {
            return .init(kind: .checking, progress: progress, progressText: count)
        }
        return .init(kind: .installing, progress: progress, progressText: count)
    }

    private static func fraction(done: Int, total: Int) -> Double? {
        guard total > 0 else { return nil }
        return min(1, max(0, Double(done) / Double(total)))
    }

    private static func countText(done: Int, total: Int) -> String {
        guard total > 0 else { return "" }
        return "\(min(total, max(0, done)))/\(total)"
    }

    private static func percentText(_ progress: Double) -> String {
        "\(Int((min(1, max(0, progress)) * 100).rounded()))%"
    }
}

private struct LiveDeckSourceRow: View {
    let title: String
    let status: LiveDeckSourceStatus
    let systemImage: String
    let layout: DashboardLayout

    private var needsDetail: Bool {
        switch status {
        case .loading, .attention: true
        case .ready(let value): value != "Ready"
        case .waiting(let value): value != "On demand"
        }
    }

    var body: some View {
        HStack(spacing: layout.narrowSources ? 4 : 6) {
            if !layout.narrowSources {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 20)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(layout.narrowSources && title == "Community Apps" ? "Community" : title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let activity = status.activity {
                    LiveDeckSourceActivityView(activity: activity)
                } else if needsDetail {
                    Text(status.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(status.tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.caption2.bold())
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(.horizontal, layout.narrowSources ? 4 : 7)
        .frame(maxWidth: .infinity)
        .frame(height: layout.sourceHeight)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .contentShape(Rectangle())
    }
}

private struct LiveDeckSourceActivityView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    let activity: LiveDeckSourceActivity

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(Theme.accent.opacity(0.18), lineWidth: 2)

                if let progress = activity.normalizedProgress {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            Theme.accent,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.2),
                            value: progress
                        )
                } else {
                    Circle()
                        .trim(from: 0.08, to: 0.72)
                        .stroke(
                            Theme.accent,
                            style: StrokeStyle(lineWidth: 2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(isSpinning && !reduceMotion ? 360 : 0))
                        .animation(
                            reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false),
                            value: isSpinning
                        )
                }

                Image(systemName: activity.kind.systemImage)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 18, height: 18)

            ViewThatFits(in: .horizontal) {
                Text(activity.displayTitle).fixedSize(horizontal: true, vertical: false)
                Text(activity.progressText.flatMap { $0.isEmpty ? nil : $0 } ?? activity.label)
                    .minimumScaleFactor(0.82)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(activity.displayTitle)
        .onAppear {
            if !reduceMotion { isSpinning = true }
        }
    }
}

private enum LiveDeckSourceActivityKind: Equatable {
    case checking
    case downloading
    case transferring
    case installing
    case cleaning

    var defaultLabel: String {
        switch self {
        case .checking: return "Checking"
        case .downloading: return "Downloading"
        case .transferring: return "Transferring"
        case .installing: return "Installing"
        case .cleaning: return "Cleaning"
        }
    }

    var systemImage: String {
        switch self {
        case .checking: return "magnifyingglass"
        case .downloading: return "arrow.down.circle"
        case .transferring: return "arrow.up.arrow.down.circle"
        case .installing: return "checkmark.circle"
        case .cleaning: return "trash"
        }
    }
}

private struct LiveDeckSourceActivity: Equatable {
    let kind: LiveDeckSourceActivityKind
    let progress: Double?
    let progressText: String?
    let label: String

    init(
        kind: LiveDeckSourceActivityKind,
        progress: Double? = nil,
        progressText: String? = nil,
        label: String? = nil
    ) {
        self.kind = kind
        self.progress = progress
        self.progressText = progressText
        self.label = label ?? kind.defaultLabel
    }

    var normalizedProgress: CGFloat? {
        progress.map { CGFloat(min(1, max(0, $0))) }
    }

    var displayTitle: String {
        guard let progressText, !progressText.isEmpty else { return label }
        return "\(label) \(progressText)"
    }
}

private enum LiveDeckSourceStatus: Equatable {
    case ready(String)
    case loading(LiveDeckSourceActivity)
    case waiting(String)
    case attention(String)

    var title: String {
        switch self {
        case .ready(let value), .waiting(let value), .attention(let value): return value
        case .loading(let activity): return activity.displayTitle
        }
    }

    var activity: LiveDeckSourceActivity? {
        if case .loading(let activity) = self { return activity }
        return nil
    }

    var tint: Color {
        switch self {
        case .ready: return Theme.success
        case .loading: return Theme.accent
        case .waiting: return .secondary
        case .attention: return Theme.danger
        }
    }
}
