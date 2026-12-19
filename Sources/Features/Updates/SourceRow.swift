import SwiftUI

/// Uniform verdict vocabulary shared by every update source's row, so "Up to date" /
/// "N updates" / "Not installed" render with the identical color+copy regardless of
/// which backend (tumoflip firmware packages vs all-the-plugins community apps)
/// produced the state. Deliberately has NO "needs attention" case — exceptional states
/// (first sync, protected review, failed verify) live in the screen's separate
/// "Needs attention" card instead, so a row's badge always reads as one of these six
/// plain, comparable states and all source rows stay visually symmetric.
enum SourceBadge: Equatable {
    case notChecked
    case onDemand
    case checking
    case upToDate
    case catalogReady
    case updatesAvailable(Int, of: Int? = nil)   // of: total units, e.g. "2 of 4" for groups
    case notInstalled

    var text: String {
        switch self {
        case .notChecked: return "Tap to check"
        case .onDemand: return "On demand"
        case .checking: return "Checking…"
        case .upToDate: return "Up to date"
        case .catalogReady: return "Catalog ready"
        case .updatesAvailable(let n, let of):
            if let of { return "\(n) of \(of) need updates" }
            return "\(n) update\(n == 1 ? "" : "s")"
        case .notInstalled: return "Not installed"
        }
    }

    var color: Color {
        switch self {
        case .notChecked, .onDemand, .notInstalled: return .secondary
        case .checking: return .secondary
        case .upToDate, .catalogReady: return Theme.success
        case .updatesAvailable: return Theme.accent
        }
    }

    var systemImage: String {
        switch self {
        case .notChecked: return "questionmark.circle"
        case .onDemand: return "clock.arrow.circlepath"
        case .checking: return "ellipsis.circle"
        case .upToDate: return "checkmark.circle.fill"
        case .catalogReady: return "checkmark.seal.fill"
        case .updatesAvailable: return "arrow.down.circle.fill"
        case .notInstalled: return "circle.dashed"
        }
    }
}

/// One row in the "Sources" card — identical geometry for every update source
/// regardless of how many groups/files it represents internally, which is the actual
/// mechanism that makes every updater read as a comparable peer in one list instead
/// of a collection of differently-shaped features.
struct SourceRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    let badge: SourceBadge
    let busy: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .resizable().scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            AdaptivePair(spacing: 4) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryText)
                }
            } trailing: {
                if busy {
                    ProgressView().controlSize(.small)
                } else {
                    Label(badge.text, systemImage: badge.systemImage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(badge.color == .secondary ? Theme.secondaryText : badge.color)
                }
            }
            Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(subtitle), \(busy ? SourceBadge.checking.text : badge.text)")
    }
}

/// A compact tappable row inside the "Needs attention" card — icon + one-line text +
/// chevron, for states that need a deliberate action outside the normal browse-and-
/// install flow (first sync, protected review pending, a failed verify/cleanup).
struct AttentionRow: View {
    let systemImage: String
    let text: String
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(tint).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }
}
