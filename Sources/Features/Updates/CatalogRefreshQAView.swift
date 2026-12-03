#if DEBUG
import SwiftUI

/// Synthetic HTTP/catalog data drives the real screens, refresh handlers and models.
/// No device writes or firmware/package payloads are used by this fixture.
@MainActor
struct CatalogRefreshQAView: View {
    @StateObject private var plugins: PluginUpdater
    @StateObject private var firmware: FirmwareLibrary
    @StateObject private var packages: TumoflipUpdater
    private let mode: String

    init(mode: String) {
        self.mode = mode
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CatalogRefreshQA-\(UUID().uuidString)")
        let api = GitHubAPIClient(cacheDirectory: directory.appendingPathComponent("api"),
            credentials: CatalogRefreshNoCredentials(), sender: { request in
                let force = request.value(forHTTPHeaderField: "Cache-Control") != nil
                let object = request.url?.path.contains("all-the-plugins") == true
                    ? CatalogRefreshFixture.community(force: force)
                    : CatalogRefreshFixture.firmware(force: force)
                return GitHubHTTPResponse(statusCode: 200, headers: [:],
                    data: try JSONSerialization.data(withJSONObject: object))
            })
        let defaults = UserDefaults(suiteName: "CatalogRefreshQA.\(UUID().uuidString)")!
        let audit = ProtectedPluginAuditService(url: URL(string: "https://example.invalid/qa")!,
            cache: ProtectedPluginAuditCache(directory: directory.appendingPathComponent("audit")),
            fetch: { _ in throw URLError(.notConnectedToInternet) }, bundledData: { nil })
        let plugin = PluginUpdater(protectedAuditService: audit,
            cleanupJournalStore: .init(defaults: defaults), persistenceDefaults: defaults,
            communityCatalog: .init(apiClient: api))
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let emptyZIP = directory.appendingPathComponent("empty.zip")
            try Data([0x50, 0x4b, 0x05, 0x06] + Array(repeating: UInt8(0), count: 18))
                .write(to: emptyZIP)
            var downloads: [URL: URL] = [:]
            for force in [false, true] {
                for release in CatalogRefreshFixture.community(force: force) {
                    for asset in release["assets"] as? [[String: String]] ?? [] {
                        if let text = asset["browser_download_url"], let url = URL(string: text) {
                            downloads[url] = emptyZIP
                        }
                    }
                }
            }
            plugin.configureCatalogRefreshForTesting(downloads: downloads)
        } catch {
            preconditionFailure("Cannot prepare owned synthetic catalog fixture: \(error)")
        }
        _plugins = StateObject(wrappedValue: plugin)
        _firmware = StateObject(wrappedValue: FirmwareLibrary(catalogClient: api,
            isDeviceReady: { false }, deviceInfoReader: { throw URLError(.notConnectedToInternet) }))
        _packages = StateObject(wrappedValue: TumoflipUpdater(packageCatalogClient: .init(
            apiFetch: { repository, _, force in
                try JSONSerialization.data(withJSONObject: repository == .primary
                    ? CatalogRefreshFixture.packages(force: force) : [])
            }, assetFetch: { url, _ in
                let revision = url.path.contains("-009/") ? 9 : 8
                return try JSONSerialization.data(withJSONObject:
                    CatalogRefreshFixture.manifest(revision: revision))
            })))
    }

    var body: some View {
        NavigationStack {
            switch mode {
            case "firmware": FirmwareLibraryView(library: firmware)
            case "packages": TumoflipUpdaterView(updater: packages)
            default: PluginUpdatesDetailView(updater: plugins)
            }
        }
    }
}

private struct CatalogRefreshNoCredentials: GitHubCredentialStoring {
    func readToken() throws -> String? { nil }
    func writeToken(_ token: String?) throws {}
}

private enum CatalogRefreshFixture {
    static func community(force: Bool) -> [[String: Any]] {
        let tag = force ? "2dec2026" : "29nov2026"
        return [["tag_name": tag, "draft": false, "prerelease": false,
            "published_at": force ? "2026-12-02T20:00:00Z" : "2026-11-29T10:00:00Z",
            "assets": ["all-the-apps-base.zip", "all-the-apps-extra.zip"].map {
                ["name": $0, "browser_download_url":
                    "https://github.com/xMasterX/all-the-plugins/releases/download/\(tag)/\($0)"]
            }]]
    }

    static func firmware(force: Bool) -> [[String: Any]] {
        let version = force ? "t-flppr-fw-012" : "t-flppr-fw-011"
        return [["tag_name": version, "name": version, "body": "Synthetic refresh fixture",
            "draft": false, "prerelease": false,
            "published_at": force ? "2026-12-01T20:00:00Z" : "2026-11-29T10:00:00Z",
            "assets": [["name": "flipper-z-f7-update-\(version).tgz", "size": 1,
                "browser_download_url": "https://example.invalid/\(version).tgz",
                "digest": "sha256:" + String(repeating: "a", count: 64)]]]]
    }

    static func packages(force: Bool) -> [[String: Any]] {
        let tag = force ? "fw-packages-stable-009" : "fw-packages-stable-008"
        return [["id": force ? 9 : 8, "tag_name": tag, "body": "Synthetic refresh fixture",
            "draft": false, "assets": ["tumoflip-packages.json", "tumoflip-packages.zip"].map {
                ["name": $0, "updated_at": "2026-12-01T20:00:00Z",
                 "browser_download_url": "https://github.com/squazaryu/tumoflip-fw-packages/releases/download/\(tag)/\($0)"]
            }]]
    }

    static func manifest(revision: Int) -> [String: Any] {
        let tag = String(format: "fw-packages-stable-%03d", revision)
        return ["schema": 2, "release_id": String(repeating: revision == 9 ? "a" : "b", count: 64),
            "firmware": ["name": "tumoflip", "api": "88.23", "target": 7, "version": "t-flppr-fw-012"],
            "artifacts": [:], "packages": ["base": [], "arf": [], "module_one": [], "protocol_packs": []],
            "cleanup": [], "package_release": ["id": tag, "type": "package-only",
                "source_commit": String(repeating: "c", count: 40), "source_dirty": false,
                "source_firmware_version": "t-flppr-fw-012", "target_release_tag": "v1.0.12",
                "firmware_flash_unchanged": true, "catalog_channel": "stable",
                "catalog_revision": revision, "catalog_release_tag": tag]]
    }
}
#endif
