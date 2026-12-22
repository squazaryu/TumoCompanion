import Observation
import UIKit

/// A change belongs to the app, not to the lifetime of a settings screen.
@MainActor @Observable
final class AppIconSelection {
    static let shared = AppIconSelection()

    struct Issue {
        let option: AppIconOption
        let message: String
        let priorName: String?
    }

    private(set) var pending: AppIconOption?
    private(set) var issue: Issue?
    private(set) var reportedName: String?
    // Optional *option*, not optional name: primary (nil) is also a real choice.
    private var accepted: AppIconOption?
    var currentName: String? {
        if let issue { return issue.priorName }
        if let accepted { return accepted.alternateName }
        return reportedName
    }

    private static let lagKey = "appIcon.acceptedWhileReadbackLags"
    private let defaults: UserDefaults?
    private let declared: Set<String>
    var hasAlternates: Bool { !declared.isEmpty }
    private let readName: () -> String?
    private let setName: (String?) async throws -> Void

    private convenience init() {
        self.init(
            declared: Self.alternates(in: Bundle.main.infoDictionary ?? [:],
                                      pad: UIDevice.current.userInterfaceIdiom == .pad),
            readName: {
                #if DEBUG && targetEnvironment(simulator)
                // Only the read is stale in this regression test. The real
                // system setter, alert and SpringBoard remain in the loop.
                if ProcessInfo.processInfo.arguments.contains("-icon-stale-primary-qa") { return nil }
                #endif
                return UIApplication.shared.alternateIconName
            },
            setName: { try await UIApplication.shared.setAlternateIconName($0) },
            defaults: .standard
        )
    }

    init(declared: Set<String>, readName: @escaping () -> String?,
         setName: @escaping (String?) async throws -> Void,
         defaults: UserDefaults? = nil) {
        self.declared = declared
        self.readName = readName
        self.setName = setName
        self.defaults = defaults
        reportedName = readName()
        // Restore a successful but unreflected choice only for the same stale
        // observation. Never send a request during initialization or refresh.
        if let saved = defaults?.dictionary(forKey: Self.lagKey) as? [String: String],
           let raw = saved["choice"], let choice = AppIconOption(rawValue: raw),
           saved["reported"] == reportedName,
           choice.alternateName.map(declared.contains) ?? true {
            accepted = choice
        } else {
            defaults?.removeObject(forKey: Self.lagKey)
        }
    }

    static func alternates(in info: [String: Any], pad: Bool) -> Set<String> {
        let icons = (pad ? info["CFBundleIcons~ipad"] : nil) ?? info["CFBundleIcons"]
        let entries = (icons as? [String: Any])?["CFBundleAlternateIcons"] as? [String: [String: Any]]
        return Set((entries ?? [:]).keys)
    }

    func refresh() {
        guard pending == nil else { return }
        let observed = readName()
        // A stale nil cannot confirm a rejected reset. Only an independent
        // transition to a declared, named alternate resolves an old warning.
        if let issue, let observed, declared.contains(observed),
           observed != reportedName, observed == issue.option.alternateName {
            accepted = nil
            defaults?.removeObject(forKey: Self.lagKey)
            self.issue = nil
        }
        reportedName = observed
        guard let accepted else { return }
        // Readbacks can arrive out of order, including *after* a successful reset.
        // Never replay the saved request. Only bridge a gap for this exact report.
        if reportedName == accepted.alternateName {
            defaults?.removeObject(forKey: Self.lagKey)
        } else {
            var saved = ["choice": accepted.rawValue]
            saved["reported"] = reportedName
            defaults?.set(saved, forKey: Self.lagKey)
        }
    }

    /// Reserve the operation synchronously, before another tap or view dismissal.
    @discardableResult
    func select(_ option: AppIconOption) -> Task<Void, Never>? {
        guard pending == nil else { return nil }
        refresh()
        let priorName = currentName
        let requested = option.alternateName
        if let requested, !declared.contains(requested) {
            issue = Issue(option: option, message: "\(option.label) is missing from this installation. Re-sign the original IPA without replacing its icon.",
                          priorName: priorName)
            return nil
        }

        // An explicit tap must reach UIKit, including nil when the picker already
        // shows Dolphin but SpringBoard is still showing another icon.
        issue = nil
        pending = option
        return Task { @MainActor in
            defer {
                pending = nil
                refresh()
            }
            do {
                try await setName(requested)
                // Accept UIKit's completion, not the tap or an immediate readback.
                accepted = option
            } catch is CancellationError where Task.isCancelled {
                return
            } catch {
                issue = Issue(option: option, message: option.changeError(error), priorName: priorName)
            }
        }
    }
}
