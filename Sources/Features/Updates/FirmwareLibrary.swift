import CryptoKit
import Foundation
import SWCompression

struct FirmwareRelease: Identifiable, Equatable {
    let id: String
    let tag: String
    let title: String
    let version: String
    let channel: TumoflipFirmwareChannel
    let publishedAt: Date
    let notes: String
    let updaterURL: URL
    let updaterSize: Int64
    let updaterSHA256: String?
    let checksumsURL: URL?
    let manifestURL: URL?

    var cacheFileName: String { updaterURL.lastPathComponent }
    var updateDirectoryName: String { "f7-update-\(version)" }

    /// Presentation only: keep the full build suffix, even for a one-row group.
    /// Transfer paths and release identity continue to use the original version.
    var catalogLabel: String {
        let prefixes = channel == .dev ? ["t-dev-"] : ["t-flppr-fw-", "tmwhflpprarf"]
        let prefix = prefixes.first { version.hasPrefix($0) && version.count > $0.count }
        let suffix = prefix.map { String(version.dropFirst($0.count)) } ?? version
        return "\(channel.label) \(suffix)"
    }

    var versionLine: String {
        let numbers = version.split(whereSeparator: { !$0.isNumber })
        if version.hasPrefix("t-flppr-fw-"), numbers.count == 1 {
            return String(numbers[0])
        }
        if channel == .dev, version.hasPrefix("t-dev-"), numbers.count == 2 {
            return String(numbers[0])
        }
        guard numbers.count >= 2 else { return version }
        return "\(numbers[0])-\(numbers[1])"
    }

    var buildLabel: String {
        let numbers = version.split(whereSeparator: { !$0.isNumber })
        guard channel == .dev else { return "Release" }
        if numbers.count == 2 { return "Beta \(numbers[1])" }
        guard numbers.count >= 3 else { return "Release" }
        return "Beta \(numbers[2])"
    }
}

struct FirmwareVersionGroup: Identifiable, Equatable {
    let id: String
    let line: String
    let releases: [FirmwareRelease]
}

enum FirmwareReleaseGrouping {
    static func group(_ releases: [FirmwareRelease]) -> [FirmwareVersionGroup] {
        var order: [String] = []
        var grouped: [String: [FirmwareRelease]] = [:]

        for release in releases {
            let channel = release.channel == .dev ? "dev" : "main"
            let key = "\(channel)-\(release.versionLine)"
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(release)
        }

        return order.compactMap { key in
            guard let releases = grouped[key], let first = releases.first else { return nil }
            return FirmwareVersionGroup(id: key, line: first.versionLine, releases: releases)
        }
    }
}

enum FirmwareReleasePolicy {
    static func visible(
        _ releases: [FirmwareRelease],
        channel: TumoflipFirmwareChannel,
        limit: Int = 20
    ) -> [FirmwareRelease] {
        let channelReleases = releases.filter { $0.channel == channel }
        guard channel == .dev,
              let latestMainDate = releases.lazy
                  .filter({ $0.channel == .stable })
                  .map(\.publishedAt)
                  .max() else {
            return Array(channelReleases.prefix(limit))
        }

        let newerDevReleases = channelReleases.filter { $0.publishedAt > latestMainDate }
        if !newerDevReleases.isEmpty {
            return Array(newerDevReleases.prefix(limit))
        }

        // A stable promotion can be published after the last Dev build on the
        // same firmware line. Keep that line inspectable so a user on Dev does
        // not get an empty catalog immediately after Stable is cut, while still
        // hiding older development lines that are no longer related to Main.
        guard let latestMain = releases.lazy
            .filter({ $0.channel == .stable })
            .max(by: { $0.publishedAt < $1.publishedAt }) else {
            return Array(channelReleases.prefix(limit))
        }
        return Array(
            channelReleases.lazy
                .filter { $0.versionLine == latestMain.versionLine }
                .prefix(limit)
        )
    }
}

struct FirmwareArchiveFile: Equatable {
    let name: String
    let data: Data
}

enum FirmwareLibraryError: LocalizedError, Equatable {
    case invalidResponse
    case missingChecksum
    case checksumMismatch
    case invalidArchive(String)
    case flipperNotReady
    case alreadyBusy
    case stopped
    case deviceVerifyFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "GitHub returned an invalid firmware catalog response."
        case .missingChecksum: return "This release has no SHA-256 checksum for its updater."
        case .checksumMismatch: return "The downloaded updater failed SHA-256 verification. Nothing was written to the Flipper."
        case .invalidArchive(let reason): return "The updater archive is invalid: \(reason)."
        case .flipperNotReady: return "Connect the Flipper over BLE, or select its SD card over USB."
        case .alreadyBusy: return "Another firmware transfer is already running."
        case .stopped: return "Stopped before the next file. The incomplete update folder was removed."
        case .deviceVerifyFailed(let file): return "On-device verification failed for \(file). The incomplete update folder was removed."
        }
    }
}

enum FirmwareArchive {
    static let requiredFiles = [
        "firmware.dfu", "radio.bin", "resources.ths", "splash.bin", "updater.bin", "update.fuf",
    ]

    static func decode(_ tgz: Data, expectedDirectory: String) throws -> [FirmwareArchiveFile] {
        let tar: Data
        do {
            tar = try GzipArchive.unarchive(archive: tgz)
        } catch {
            throw FirmwareLibraryError.invalidArchive("GZip stream cannot be decoded")
        }

        let entries: [TarEntry]
        do {
            entries = try TarContainer.open(container: tar)
        } catch {
            throw FirmwareLibraryError.invalidArchive("TAR container cannot be decoded")
        }

        var files: [String: Data] = [:]
        for entry in entries {
            guard entry.info.type == .regular else { continue }
            guard let data = entry.data else { continue }
            let components = entry.info.name.split(separator: "/", omittingEmptySubsequences: true)
            guard components.count == 2,
                  components[0] == Substring(expectedDirectory),
                  !components.contains("."), !components.contains("..") else {
                throw FirmwareLibraryError.invalidArchive("unsafe path \(entry.info.name)")
            }
            let name = String(components[1])
            guard requiredFiles.contains(name), files[name] == nil else {
                throw FirmwareLibraryError.invalidArchive("unexpected or duplicate file \(name)")
            }
            files[name] = data
        }

        let missing = requiredFiles.filter { files[$0] == nil }
        guard missing.isEmpty else {
            throw FirmwareLibraryError.invalidArchive("missing \(missing.joined(separator: ", "))")
        }
        return requiredFiles.compactMap { name in files[name].map { FirmwareArchiveFile(name: name, data: $0) } }
    }
}

@MainActor
final class FirmwareLibrary: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case ready
        case preparing(version: String)
        case downloading(version: String, fraction: Double?)
        case verifying(version: String)
        case staging(version: String, file: String, doneBytes: Int64, totalBytes: Int64)
        case done(String)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var releases: [FirmwareRelease] = []
    @Published private(set) var selectedChannel: TumoflipFirmwareChannel = .stable
    @Published private(set) var installedVersion: String?
    @Published private(set) var installedAPI: String?
    @Published private(set) var transferChannel: TransferChannel = .ble
    @Published private(set) var stopRequested = false
    @Published private(set) var lastAttemptedRelease: FirmwareRelease?
    /// Firmware is intentionally on-demand from Home/Updates. It becomes a live
    /// source only after the user opens this screen, matching Community Apps and
    /// FW Packages behaviour.
    @Published private(set) var hasBeenOpened = false

    private let repo = "squazaryu/tumoflip"
    private let catalogClient: GitHubAPIClient
    private let isDeviceReady: () -> Bool
    private let deviceInfoReader: () async throws -> [(String, String)]
    private var loadTask: Task<Void, Never>?
    private var identityTask: Task<Void, Never>?
    private var hasManualChannelSelection = false
    private var operationRunning = false
    private let stopToken = StopToken()
    private let backgroundGuard = BackgroundTransferGuard(name: "firmware-stage")
    private var backgroundExpired = false

    init(
        catalogClient: GitHubAPIClient = .shared,
        isDeviceReady: @escaping () -> Bool = { FlipperBLE.shared.state == .ready },
        deviceInfoReader: @escaping () async throws -> [(String, String)] = {
            try await FlipperSystem().deviceInfo()
        }
    ) {
        self.isDeviceReady = isDeviceReady
        self.catalogClient = catalogClient
        self.deviceInfoReader = deviceInfoReader
    }

    var busy: Bool {
        switch phase {
        case .loading, .preparing, .downloading, .verifying, .staging: return true
        default: return false
        }
    }

    var hasTerminalFeedback: Bool {
        switch phase {
        case .done, .failed: return true
        default: return false
        }
    }

    var visibleReleases: [FirmwareRelease] {
        FirmwareReleasePolicy.visible(releases, channel: selectedChannel)
    }

    var visibleGroups: [FirmwareVersionGroup] {
        FirmwareReleaseGrouping.group(visibleReleases)
    }

    /// The connection card is only "Ready" when both sides of the screen's data
    /// contract are present: a loaded firmware catalog and a current device identity.
    /// BLE readiness alone is not enough to claim that the Firmware screen is ready.
    var canShowReadyStatus: Bool {
        !releases.isEmpty && installedVersion != nil
    }

    func setChannel(_ channel: TumoflipFirmwareChannel) {
        hasManualChannelSelection = true
        selectedChannel = channel
    }

    func markOpened() {
        hasBeenOpened = true
    }

    func loadIfNeeded() {
        guard releases.isEmpty, loadTask == nil else { return }
        refresh()
    }

    func refresh(forceRemote: Bool = false) {
        guard loadTask == nil else { return }
        loadTask = Task { [weak self] in
            guard let self else { return }
            await self.loadCatalog(forceRemote: forceRemote)
            self.loadTask = nil
        }
    }

    /// Awaitable counterpart used by pull-to-refresh. The existing `refresh()` API is
    /// intentionally fire-and-forget for toolbar buttons and background loading; this
    /// variant keeps the refresh indicator visible until the catalog has settled.
    func refreshAndWait(forceRemote: Bool = true) async {
        if let loadTask {
            await loadTask.value
            if !forceRemote { return }
        }
        refresh(forceRemote: forceRemote)
        if let loadTask { await loadTask.value }
    }

    func requestStop() {
        stopRequested = true
        stopToken.stop()
    }

    private func handleBackgroundExpiration() {
        guard !backgroundExpired else { return }
        backgroundExpired = true
        if var checkpoint = TransferRecoveryStore.shared.load(kind: .firmware) {
            checkpoint.state = .paused
            _ = TransferRecoveryStore.shared.save(checkpoint)
        }
        requestStop()
    }

    /// Clears stale completion feedback before presenting a new transfer intent.
    /// Active operations are never interrupted or reset by this helper.
    func clearTerminalFeedback() {
        guard !busy else { return }
        switch phase {
        case .done, .failed:
            phase = .ready
        default:
            break
        }
    }

    func stage(_ release: FirmwareRelease) async {
        guard !operationRunning else {
            phase = .failed(FirmwareLibraryError.alreadyBusy.localizedDescription)
            return
        }
        operationRunning = true
        lastAttemptedRelease = release
        stopRequested = false
        stopToken.reset()
        backgroundExpired = false
        phase = .preparing(version: release.version)
        backgroundGuard.begin { [weak self] in
            self?.handleBackgroundExpiration()
        }
        let recoveryStore = TransferRecoveryStore.shared
        let recoveryID = UUID()
        _ = recoveryStore.save(TransferRecoveryCheckpoint(
            id: recoveryID,
            kind: .firmware,
            releaseID: release.id,
            completed: 0,
            total: 1,
            detail: release.version
        ))
        defer {
            backgroundGuard.end()
            recoveryStore.clear(kind: .firmware)
            operationRunning = false
        }

        let store = TransferChannelStore.shared.activeStore
        transferChannel = store.channel
        if store.channel == .ble,
           await FlipperBLE.shared.waitUntilReady(timeout: 10) == false {
            phase = .failed(FirmwareLibraryError.flipperNotReady.localizedDescription)
            return
        }

        let remoteRoot = "/ext/update/\(release.updateDirectoryName)"
        let activity = InstallActivityController()
        let reporter = TransferActivityReporter(channel: store.channel)
        var activityCompleted = 0
        var activityTotal = 1
        var activityBytes: Int64 = 0
        var activityByteTotal: Int64 = 0
        activity.start(total: 0, title: "Tumoflip firmware", stage: .preparing, unit: .indeterminate)
        do {
            let archiveData = try await cachedArchive(for: release, activity: activity)
            try Task.checkCancellation()
            if stopToken.isStopped { throw FirmwareLibraryError.stopped }
            phase = .verifying(version: release.version)
            activity.update(current: 0, total: 0, detail: "Checking updater SHA-256 and archive",
                            stage: .verifying, unit: .indeterminate)
            let expected = try await expectedSHA256(for: release)
            guard Self.sha256(archiveData) == expected else {
                throw FirmwareLibraryError.checksumMismatch
            }
            let files = try FirmwareArchive.decode(
                archiveData, expectedDirectory: release.updateDirectoryName)
            let ordered = files.filter { $0.name != "update.fuf" } + files.filter { $0.name == "update.fuf" }
            activityTotal = max(1, ordered.count)
            let total = Int64(ordered.reduce(0) { $0 + $1.data.count })
            activityByteTotal = total
            var completed: Int64 = 0

            try? await store.delete(remoteRoot, recursive: true)
            if stopToken.isStopped { throw FirmwareLibraryError.stopped }
            try await store.makeDirectory("/ext/update")
            try await store.makeDirectory(remoteRoot)
            activity.update(current: 0, total: Int(clamping: total), detail: "Starting…",
                            stage: .staging, unit: .bytes)
            _ = await reporter.prepare()
            reporter.begin("firmware \(release.version)")
            defer { reporter.end() }

            for (index, file) in ordered.enumerated() {
                if stopToken.isStopped { throw FirmwareLibraryError.stopped }
                let finalPath = "\(remoteRoot)/\(file.name)"
                let tempPath = "\(finalPath).part"
                phase = .staging(
                    version: release.version, file: file.name,
                    doneBytes: completed, totalBytes: total)
                reporter.progress(file.name, force: true)
                let base = completed
                let report = activity.byteProgress(
                    stage: .staging, detail: file.name, initial: base, total: total
                ) { [weak self] written, expected in
                    self?.phase = .staging(version: release.version, file: file.name,
                                           doneBytes: written, totalBytes: expected)
                }
                try await stageFile(
                    file, tempPath: tempPath, finalPath: finalPath,
                    store: store, release: release, base: base, total: total, progress: report)
                completed += Int64(file.data.count)
                activityBytes = completed
                activityCompleted = index + 1
                if var checkpoint = recoveryStore.load(), checkpoint.id == recoveryID {
                    checkpoint.completed = activityCompleted
                    checkpoint.total = activityTotal
                    checkpoint.detail = file.name
                    _ = recoveryStore.save(checkpoint)
                }
                activity.update(
                    current: Int(clamping: completed),
                    total: Int(clamping: total),
                    detail: file.name
                )
            }

            await activity.succeed(
                completed: Int(clamping: total),
                total: Int(clamping: total),
                detail: "Firmware package staged"
            )
            phase = .done("\(release.version) is ready in Archive > update.")
        } catch {
            try? await store.delete(remoteRoot, recursive: true)
            if UpdateTaskCancellation.isCancellation(error) {
                await activity.stop(
                    completed: Int(clamping: activityBytes),
                    total: Int(clamping: activityByteTotal),
                    detail: "Staging stopped"
                )
                phase = .ready
            } else {
                await activity.fail(
                    completed: Int(clamping: activityBytes),
                    total: Int(clamping: activityByteTotal),
                    detail: error.localizedDescription
                )
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func stageFile(
        _ file: FirmwareArchiveFile,
        tempPath: String,
        finalPath: String,
        store: any DeviceFileStore,
        release: FirmwareRelease,
        base: Int64,
        total: Int64,
        progress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws {
        let attempts = store.channel == .ble ? 3 : 1
        var lastError: Error = FirmwareLibraryError.deviceVerifyFailed(file.name)

        for attempt in 1...attempts {
            do {
                if store.channel == .ble,
                   await FlipperBLE.shared.waitUntilReady(timeout: attempt == 1 ? 6 : 15) == false {
                    throw FirmwareLibraryError.flipperNotReady
                }
                try? await store.delete(tempPath, recursive: false)
                try await store.write(
                    tempPath,
                    data: file.data,
                    progress: { sent in
                        progress(base + Int64(min(file.data.count, max(0, sent))), total)
                    },
                    isStopRequested: { [stopToken] in stopToken.isStopped }
                )
                guard await store.md5(tempPath) == Self.md5(file.data) else {
                    throw FirmwareLibraryError.deviceVerifyFailed(file.name)
                }
                if stopToken.isStopped { throw FirmwareLibraryError.stopped }
                try? await store.delete(finalPath, recursive: false)
                if stopToken.isStopped { throw FirmwareLibraryError.stopped }
                try await store.move(tempPath, to: finalPath)
                return
            } catch {
                lastError = error
                try? await store.delete(tempPath, recursive: false)
                guard attempt < attempts, !stopToken.isStopped else { break }
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }
        if stopToken.isStopped { throw FirmwareLibraryError.stopped }
        throw lastError
    }

    private func loadCatalog(forceRemote: Bool) async {
        let prior = releases
        phase = .loading
        do {
            await refreshInstalledIdentity()
            var pages: [Data] = []
            let perPage = 100
            for page in 1...20 {
                var components = URLComponents(string: "https://api.github.com/repos/\(repo)/releases")!
                components.queryItems = [
                    URLQueryItem(name: "per_page", value: String(perPage)),
                    URLQueryItem(name: "page", value: String(page)),
                ]
                let result = try await catalogClient.data(
                    from: components.url!, forceRemote: forceRemote)
                guard let array = try JSONSerialization.jsonObject(with: result.data) as? [Any] else {
                    throw FirmwareLibraryError.invalidResponse
                }
                pages.append(result.data)
                if array.count < perPage { break }
                if page == 20 { throw FirmwareLibraryError.invalidResponse }
            }
            releases = try FirmwareCatalog.decode(pages)
            phase = .ready
        } catch {
            if UpdateTaskCancellation.isCancellation(error) {
                releases = prior
                phase = prior.isEmpty ? .idle : .ready
            } else {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Re-read the installed firmware identity once the BLE link is genuinely RPC-ready.
    /// Catalog loading can begin while Home already shows a connected/ready rail; keeping
    /// this retry independent means an early device_info miss cannot leave Firmware stuck
    /// on "Flipper not identified" until the user manually refreshes the catalog.
    func refreshInstalledIdentity() async {
        guard isDeviceReady() else { return }
        if let identityTask {
            await identityTask.value
            return
        }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            guard let info = try? await self.deviceInfoReader() else { return }
            self.applyInstalledIdentity(TumoflipDeviceIdentity(deviceInfo: info))
        }
        identityTask = task
        await task.value
        identityTask = nil
    }

    func applyInstalledIdentity(_ identity: TumoflipDeviceIdentity) {
        installedVersion = identity.firmwareVersion
        installedAPI = identity.firmwareAPI
        if !hasManualChannelSelection, let channel = identity.inferredChannel {
            selectedChannel = channel
        }
    }

    private func cachedArchive(
        for release: FirmwareRelease, activity: InstallActivityController
    ) async throws -> Data {
        let directory = try Self.cacheDirectory(for: release)
        let file = directory.appendingPathComponent(release.cacheFileName)
        if let data = try? Data(contentsOf: file),
           let expected = try? await expectedSHA256(for: release),
           Self.sha256(data) == expected {
            return data
        }

        phase = .downloading(version: release.version, fraction: nil)
        let report = activity.byteProgress(stage: .downloading, detail: release.cacheFileName) { [weak self] written, expected in
            self?.phase = .downloading(version: release.version,
                                      fraction: expected > 0 ? min(1, Double(written) / Double(expected)) : nil)
        }
        let delegate = InstallDownloadProgressDelegate(report: report)
        let (temporary, _) = try await URLSession.shared.download(from: release.updaterURL, delegate: delegate)
        let data = try Data(contentsOf: temporary)
        guard release.updaterSize <= 0 || Int64(data.count) == release.updaterSize else {
            throw FirmwareLibraryError.invalidResponse
        }
        let expected = try await expectedSHA256(for: release)
        guard Self.sha256(data) == expected else { throw FirmwareLibraryError.checksumMismatch }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        return data
    }

    private func expectedSHA256(for release: FirmwareRelease) async throws -> String {
        if let digest = release.updaterSHA256 { return digest }
        guard let url = release.checksumsURL else { throw FirmwareLibraryError.missingChecksum }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else {
            throw FirmwareLibraryError.missingChecksum
        }
        for line in text.split(whereSeparator: { $0.isNewline }) {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            if parts.count >= 2,
               String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "*")) == release.cacheFileName {
                let digest = String(parts[0]).lowercased()
                if digest.count == 64 { return digest }
            }
        }
        throw FirmwareLibraryError.missingChecksum
    }

    private static func cacheDirectory(for release: FirmwareRelease) throws -> URL {
        let base = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        let safeTag = release.tag.replacingOccurrences(of: "/", with: "_")
        return base.appendingPathComponent("FirmwareLibrary", isDirectory: true)
            .appendingPathComponent(safeTag, isDirectory: true)
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func md5(_ data: Data) -> String {
        Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

#if DEBUG
extension FirmwareLibrary {
    static func releaseLabelsQAFixture(_ mode: String) -> FirmwareLibrary {
        let library = FirmwareLibrary(isDeviceReady: { false },
            deviceInfoReader: { throw URLError(.notConnectedToInternet) })
        let channel: TumoflipFirmwareChannel = mode == "stable" ? .stable : .dev
        let versions: [String]
        switch mode {
        case "stable": versions = ["t-flppr-fw-012"]
        case "multiple": versions = ["t-dev-012-002", "t-dev-012-001"]
        case "legacy": versions = ["t-dev-089-040-002", "t-dev-089-040-001"]
        default: versions = ["t-dev-012-001"]
        }
        library.releases = versions.map { version in
            FirmwareRelease(id: version, tag: version, title: version, version: version,
                channel: channel, publishedAt: Date(timeIntervalSince1970: 1000),
                notes: "Synthetic label fixture; no transfer is performed.",
                updaterURL: URL(string: "https://example.invalid/\(version).tgz")!,
                updaterSize: 1, updaterSHA256: nil, checksumsURL: nil, manifestURL: nil)
        }
        library.installedVersion = "t-flppr-fw-012"
        library.installedAPI = "88.23"
        library.selectedChannel = channel
        library.phase = .ready
        return library
    }

    static func layoutQAFixture(
        phase: Phase = .ready,
        selectedChannel: TumoflipFirmwareChannel = .stable,
        devHistoryPromoted: Bool = false,
        devLineSuperseded: Bool = false
    ) -> FirmwareLibrary {
        let library = FirmwareLibrary()
        let baseDate = Date(timeIntervalSince1970: 1_787_875_200)

        func release(
            _ version: String,
            channel: TumoflipFirmwareChannel,
            daysAgo: Double,
            size: Int64
        ) -> FirmwareRelease {
            FirmwareRelease(
                id: version,
                tag: version,
                title: version,
                version: version,
                channel: channel,
                publishedAt: baseDate.addingTimeInterval(-daysAgo * 86_400),
                notes: "Deterministic firmware layout fixture.",
                updaterURL: URL(string: "https://example.invalid/\(version).tgz")!,
                updaterSize: size,
                updaterSHA256: String(repeating: "a", count: 64),
                checksumsURL: nil,
                manifestURL: nil
            )
        }

        library.releases = [
            release("t-dev-008-002", channel: .dev, daysAgo: devHistoryPromoted ? 2 : 0, size: 1_920_000),
            release("t-dev-008-001", channel: .dev, daysAgo: devHistoryPromoted ? 3 : 1, size: 1_910_000),
            release("t-flppr-fw-008", channel: .stable, daysAgo: devHistoryPromoted ? 0 : 2, size: 1_900_000),
            release("t-flppr-fw-007", channel: .stable, daysAgo: 8, size: 1_860_000),
        ]
        library.installedVersion = devHistoryPromoted ? "t-dev-008-027" : "t-flppr-fw-007"
        library.installedAPI = devHistoryPromoted ? "88.7" : "88.4"
        if devLineSuperseded {
            library.releases = [
                release("t-flppr-fw-010", channel: .stable, daysAgo: 0, size: 4_692_676),
                release("t-dev-009-039", channel: .dev, daysAgo: 5, size: 4_670_000),
                release("t-flppr-fw-008", channel: .stable, daysAgo: 30, size: 4_574_925),
            ]
            library.installedVersion = "t-dev-009-039"
            library.installedAPI = "88.23"
        }
        library.selectedChannel = selectedChannel
        library.phase = phase
        return library
    }

    static func identityPendingQAFixture() -> FirmwareLibrary {
        let library = layoutQAFixture()
        library.installedVersion = nil
        library.installedAPI = nil
        return library
    }
}
#endif

enum FirmwareCatalog {
    static func decode(_ data: Data) throws -> [FirmwareRelease] {
        try decode([data])
    }

    static func decode(_ pages: [Data]) throws -> [FirmwareRelease] {
        let records = try pages.flatMap {
            try JSONDecoder.github.decode([GitHubRelease].self, from: $0)
        }
        let sorted = records
            .compactMap(mapRelease)
            .sorted { $0.publishedAt > $1.publishedAt }
        var versions = Set<String>()
        return sorted.filter { versions.insert($0.version).inserted }
    }

    private static func mapRelease(_ release: GitHubRelease) -> FirmwareRelease? {
        guard !release.draft,
              TumoflipReleaseCatalogPolicy.isVisible(body: release.body),
              let publishedAt = release.publishedAt,
              let updater = release.assets.first(where: {
                  $0.name.hasPrefix("flipper-z-f7-update-") && $0.name.hasSuffix(".tgz")
              }) else { return nil }
        let version = updater.name
            .replacingOccurrences(of: "flipper-z-f7-update-", with: "")
            .replacingOccurrences(of: ".tgz", with: "")
        guard let channel = TumoflipFirmwareChannel.infer(version: version),
              (channel == .dev) == release.prerelease else { return nil }
        let digest = updater.digest.flatMap { value -> String? in
            guard value.hasPrefix("sha256:") else { return nil }
            return String(value.dropFirst("sha256:".count)).lowercased()
        }
        let checksums = release.assets.first { $0.name.hasSuffix("SHA256SUMS") }
        let manifest = release.assets.first { $0.name == "tumoflip-packages.json" }
        let title = release.name.flatMap { $0.isEmpty ? nil : $0 } ?? release.tagName
        return FirmwareRelease(
            id: release.tagName, tag: release.tagName, title: title,
            version: version, channel: channel, publishedAt: publishedAt,
            notes: release.body ?? "", updaterURL: updater.downloadURL,
            updaterSize: updater.size, updaterSHA256: digest,
            checksumsURL: checksums?.downloadURL, manifestURL: manifest?.downloadURL)
    }
}

private struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let downloadURL: URL
        let size: Int64
        let digest: String?

        enum CodingKeys: String, CodingKey {
            case name, size, digest
            case downloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let publishedAt: Date?
    let prerelease: Bool
    let draft: Bool
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case name, body, prerelease, draft, assets
        case tagName = "tag_name"
        case publishedAt = "published_at"
    }
}

private extension JSONDecoder {
    static var github: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
