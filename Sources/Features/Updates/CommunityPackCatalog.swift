import Foundation

struct CommunityPackRelease {
    let tag: String
    let publishedAt: Date
    let assets: [String: URL]

    var hasPacks: Bool {
        assets["all-the-apps-base.zip"] != nil && assets["all-the-apps-extra.zip"] != nil
    }
}

/// Auto and the release picker share one dated catalog. GitHub's manually assigned
/// "latest" label is not evidence that no newer complete Community Pack exists.
struct CommunityPackCatalogClient {
    private let apiClient: GitHubAPIClient
    private let baseURL = URL(string: "https://api.github.com/repos/xMasterX/all-the-plugins")!

    init(apiClient: GitHubAPIClient = .shared) {
        self.apiClient = apiClient
    }

    func available(forceRemote: Bool = false) async throws -> [CommunityPackRelease] {
        let url = URL(string: baseURL.absoluteString + "/releases?per_page=20")!
        let result = try await apiClient.data(from: url, forceRemote: forceRemote)
        guard let entries = try JSONSerialization.jsonObject(with: result.data) as? [[String: Any]] else {
            throw GitHubAPIError.invalidJSON
        }
        return entries.compactMap(Self.decode).sorted {
            if $0.publishedAt != $1.publishedAt { return $0.publishedAt > $1.publishedAt }
            return $0.tag.compare($1.tag, options: .numeric) == .orderedDescending
        }
    }

    func release(pinnedTag: String?, forceRemote: Bool = false) async throws -> CommunityPackRelease {
        if let tag = pinnedTag {
            let url = baseURL.appendingPathComponent("releases/tags").appendingPathComponent(tag)
            let result = try await apiClient.data(from: url, forceRemote: forceRemote)
            guard let entry = try JSONSerialization.jsonObject(with: result.data) as? [String: Any],
                  let release = Self.decode(entry), release.tag == tag, release.hasPacks else {
                throw GitHubAPIError.invalidJSON
            }
            return release
        }
        guard let release = try await available(forceRemote: forceRemote).first(where: \.hasPacks) else {
            throw GitHubAPIError.invalidJSON
        }
        return release
    }

    private static func decode(_ entry: [String: Any]) -> CommunityPackRelease? {
        guard entry["draft"] as? Bool != true, entry["prerelease"] as? Bool != true,
              let tag = entry["tag_name"] as? String, !tag.isEmpty,
              let date = entry["published_at"] as? String,
              let published = ISO8601DateFormatter().date(from: date),
              let entries = entry["assets"] as? [[String: Any]] else { return nil }
        var assets: [String: URL] = [:]
        for asset in entries {
            guard let name = asset["name"] as? String,
                  let value = asset["browser_download_url"] as? String,
                  let url = URL(string: value), url.scheme == "https", url.host == "github.com",
                  url.user == nil, url.password == nil,
                  url.path.hasPrefix("/xMasterX/all-the-plugins/releases/download/"),
                  url.lastPathComponent == name else { continue }
            if assets.updateValue(url, forKey: name) != nil { return nil }
        }
        return CommunityPackRelease(tag: tag, publishedAt: published, assets: assets)
    }
}
