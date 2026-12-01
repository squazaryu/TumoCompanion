import Foundation

/// Raw installer work units are intentionally distinct from physical files/bytes.
public enum InstallProgressUnit: String, Codable, Hashable, Sendable {
    case files, bytes, work, indeterminate
}

public enum InstallProgressStage: String, Codable, Hashable, Sendable {
    case preparing, downloading, verifying, installing, staging, cleaning

    public var title: String {
        switch self {
        case .preparing: return "Preparing"
        case .downloading: return "Downloading"
        case .verifying: return "Verifying"
        case .installing: return "Installing"
        case .staging: return "Sending to Flipper"
        case .cleaning: return "Cleaning up"
        }
    }
}

/// Pure, bounded presentation shared by the app and every Live Activity size.
public struct InstallProgressDisplay: Sendable {
    public let current: Int
    public let total: Int
    public let unit: InstallProgressUnit

    public init(current: Int, total: Int, unit: InstallProgressUnit) {
        self.current = max(0, current)
        self.total = max(0, total)
        self.unit = unit
    }

    public var isIndeterminate: Bool { unit == .indeterminate || total == 0 }

    public var fraction: Double {
        guard !isIndeterminate else { return 0 }
        return Double(min(current, total)) / Double(total)
    }

    public var percentage: String {
        guard !isIndeterminate else { return "…" }
        // Floating-point rounding near Int.max must not finish unfinished work.
        let value = Int((fraction * 100).rounded(.down))
        return "\(current < total ? min(99, value) : 100)%"
    }

    public var counter: String? {
        switch unit {
        case .files:
            guard total > 0 else { return nil }
            return "\(min(current, total)) / \(total) files"
        case .bytes:
            let sent = Self.bytes(total > 0 ? min(current, total) : current)
            return total > 0 ? "\(sent) / \(Self.bytes(total))" : sent
        case .work, .indeterminate:
            // Weighted units (e.g. 200/file) are not a user-facing quantity.
            return nil
        }
    }

    private static func bytes(_ count: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
    }
}
