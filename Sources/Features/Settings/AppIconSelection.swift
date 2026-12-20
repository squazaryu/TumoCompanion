import Observation
import UIKit

/// The installed bundle can differ from the build (for example after signing).
/// The checkmark always follows UIKit, never just the last button tapped.
@MainActor @Observable
final class AppIconSelection {
    struct Issue {
        let option: AppIconOption
        let message: String
        let awaitingConfirmation: Bool
    }

    private(set) var currentName: String?
    private(set) var pending: AppIconOption?
    private(set) var issue: Issue?
    private let declared: Set<String>
    var hasAlternates: Bool { !declared.isEmpty }
    private let readName: () -> String?
    private let setName: (String?) async throws -> Void
    private let wait: (Duration) async throws -> Void

    convenience init() {
        self.init(
            declared: Self.alternates(in: Bundle.main.infoDictionary ?? [:],
                                      pad: UIDevice.current.userInterfaceIdiom == .pad),
            readName: { UIApplication.shared.alternateIconName },
            setName: { try await UIApplication.shared.setAlternateIconName($0) }
        )
    }

    init(declared: Set<String>, readName: @escaping () -> String?,
         setName: @escaping (String?) async throws -> Void,
         wait: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.declared = declared
        self.readName = readName
        self.setName = setName
        self.wait = wait
        self.currentName = readName()
    }

    static func alternates(in info: [String: Any], pad: Bool) -> Set<String> {
        let icons = (pad ? info["CFBundleIcons~ipad"] : nil) ?? info["CFBundleIcons"]
        let entries = (icons as? [String: Any])?["CFBundleAlternateIcons"] as? [String: [String: Any]]
        return Set((entries ?? [:]).keys)
    }

    func refresh() {
        currentName = readName()
        if let issue, issue.awaitingConfirmation, issue.option.alternateName == currentName {
            self.issue = nil
        }
    }

    func select(_ option: AppIconOption) async {
        guard pending == nil, !Task.isCancelled else { return }
        refresh()
        issue = nil
        let requested = option.alternateName
        guard requested != currentName else { return }
        if let requested, !declared.contains(requested) {
            issue = Issue(option: option, message: "\(option.label) is missing from this installation. Re-sign the original IPA without replacing its icon.",
                          awaitingConfirmation: false)
            return
        }
        pending = option
        defer {
            // Leaving the picker cancels observation, not the UIKit operation.
            if Task.isCancelled { refresh() }
            pending = nil
        }
        do {
            try await setName(requested)
            try Task.checkCancellation()
            refresh()
            // A successful request can precede an updated SpringBoard readback.
            // Poll only the read-only property; never send the request twice.
            for delay in [100, 200, 400, 800, 1500] {
                if currentName == requested { return }
                try await wait(.milliseconds(delay))
                try Task.checkCancellation()
                refresh()
            }
            if let message = option.changeError(actualName: currentName, error: nil) {
                issue = Issue(option: option, message: message, awaitingConfirmation: true)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            refresh()
            if let message = option.changeError(actualName: currentName, error: error) {
                issue = Issue(option: option, message: message, awaitingConfirmation: false)
            }
        }
    }
}
