import BackgroundTasks
import Foundation
import UserNotifications
import os

struct UpdateReleaseSource: Equatable {
    let repo: String
    let lastTagKey: String
    let title: String
    let body: (String) -> String

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.repo == rhs.repo
            && lhs.lastTagKey == rhs.lastTagKey
            && lhs.title == rhs.title
    }
}

enum UpdateNotificationError: Error {
    case notificationsDisabled
}

/// Watches release tags in two complementary ways:
///
/// - an immediate, throttled check whenever the app becomes active;
/// - an opportunistic BGAppRefresh check when iOS grants background time.
///
/// BGAppRefresh's earliestBeginDate is not a delivery deadline, so the foreground
/// check removes the common one-day delay. Guaranteed server-time alerts would still
/// require a webhook + APNs backend.
enum PluginUpdateMonitor {
    static let taskID = "com.tumoflip.unleashedcompanion.plugincheck"
    static let foregroundCheckKey = "releaseMonitorLastForegroundCheck"
    static let foregroundCheckInterval: TimeInterval = 20 * 60

    static let sources: [UpdateReleaseSource] = [
        UpdateReleaseSource(
            repo: "xMasterX/all-the-plugins",
            lastTagKey: "pluginLastNotifiedTag",
            title: "New Flipper plugin pack",
            body: {
                "all-the-plugins \($0) is available — open Updates to install the changes."
            }
        ),
        UpdateReleaseSource(
            repo: "justcallmekoko/ESP32Marauder",
            lastTagKey: "esp32LastNotifiedTag",
            title: "New ESP32 Marauder firmware",
            body: {
                "ESP32Marauder \($0) is out — open Home → ESP32 Firmware to flash it."
            }
        ),
    ]

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    static func applicationDidBecomeActive() {
        enableIfNeeded()
        schedule()
        Task { await checkForegroundIfNeeded() }
    }

    static func enableIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else {
                schedule()
                return
            }
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in
                schedule()
            }
        }
    }

    @discardableResult
    static func schedule(
        now: Date = Date(),
        submit: @escaping @Sendable (BGAppRefreshTaskRequest) async throws -> Void = {
            try await BGTaskScheduler.shared.submitTaskRequest($0)
        }
    ) -> Task<Bool, Never> {
        // iOS 27 submission can block; never inherit the UI caller's actor.
        Task.detached(priority: .utility) {
            let request = BGAppRefreshTaskRequest(identifier: taskID)
            request.earliestBeginDate = now.addingTimeInterval(60 * 60)
            do {
                try await submit(request)
                return true
            } catch {
                let log = Logger(subsystem: "com.tumoflip.unleashedcompanion", category: "background-refresh")
                log.warning("Could not schedule update check (code \((error as NSError).code, privacy: .public))")
                return false
            }
        }
    }

    static func checkForegroundIfNeeded(
        now: Date = Date(),
        defaults: UserDefaults = .standard
    ) async {
        let last = defaults.object(forKey: foregroundCheckKey) as? Date
        guard last.map({ now.timeIntervalSince($0) >= foregroundCheckInterval }) ?? true else {
            return
        }
        defaults.set(now, forKey: foregroundCheckKey)
        _ = await check()
    }

    @discardableResult
    static func check() async -> Bool {
        async let releaseTags = check(
            defaults: .standard,
            sources: sources,
            latestTag: latestTag,
            deliver: deliver
        )
        async let flashPackages = ESP32FlashPackageMonitor.check()
        let tagsSucceeded = await releaseTags
        let packagesSucceeded = await flashPackages
        return tagsSucceeded && packagesSucceeded
    }

    /// Injectable core used by unit tests. A changed tag is persisted only after the
    /// notification request is accepted, so a temporary notification failure cannot
    /// consume the release and postpone the alert until the next tag.
    @discardableResult
    static func check(
        defaults: UserDefaults,
        sources: [UpdateReleaseSource],
        latestTag: (String) async throws -> String,
        deliver: (UpdateReleaseSource, String) async throws -> Void
    ) async -> Bool {
        var allSucceeded = true
        for source in sources {
            do {
                let tag = try await latestTag(source.repo)
                let last = defaults.string(forKey: source.lastTagKey)
                if last == nil {
                    defaults.set(tag, forKey: source.lastTagKey)
                } else if tag != last {
                    try await deliver(source, tag)
                    defaults.set(tag, forKey: source.lastTagKey)
                }
            } catch {
                allSucceeded = false
            }
        }
        return allSucceeded
    }

    static func performBackgroundRefresh(
        scheduleNext: () async -> Bool = { await schedule().value },
        refresh: () async -> Bool = { await check() }
    ) async -> Bool {
        // iOS may suspend us immediately after setTaskCompleted. Await the
        // submission first, but still do this refresh if the next is denied.
        let scheduled = await scheduleNext()
        guard !Task.isCancelled else { return false }
        let refreshed = await refresh()
        return scheduled && refreshed && !Task.isCancelled
    }

    private static func handle(_ task: BGAppRefreshTask) {
        let work = Task {
            let success = await performBackgroundRefresh()
            task.setTaskCompleted(success: success)
        }
        task.expirationHandler = { work.cancel() }
    }

    private static func latestTag(_ repo: String) async throws -> String {
        if repo == "xMasterX/all-the-plugins" {
            return try await CommunityPackCatalogClient().release(pinnedTag: nil).tag
        }
        let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
        let result = try await GitHubAPIClient.shared.data(from: url)
        guard let object = try JSONSerialization.jsonObject(with: result.data) as? [String: Any],
              let tag = object["tag_name"] as? String,
              !tag.isEmpty else {
            throw GitHubAPIError.invalidJSON
        }
        return tag
    }

    private static func deliver(
        source: UpdateReleaseSource,
        tag: String
    ) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            throw UpdateNotificationError.notificationsDisabled
        }

        let content = UNMutableNotificationContent()
        content.title = source.title
        content.body = source.body(tag)
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "\(source.repo)-\(tag)",
            content: content,
            trigger: nil
        )
        try await center.add(request)
    }
}

/// Shows immediately-detected release notifications while TumoCompanion is open.
final class UpdateNotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = UpdateNotificationPresenter()

    func configure() {
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
