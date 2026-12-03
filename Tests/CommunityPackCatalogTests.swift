import Foundation
import XCTest
@testable import UnleashedCompanion

final class CommunityPackCatalogTests: XCTestCase {
    func testAutoUsesNewestPublishedCompletePackNotArrayOrderOrLatestLabel() async throws {
        let entries = [entry("29nov2026", date: "2026-11-29T10:00:00Z"),
                       entry("2dec2026p2", date: "2026-12-02T21:00:00Z", complete: false),
                       entry("2dec2026", date: "2026-12-02T20:00:00Z"),
                       entry("3dec2026-rc", date: "2026-12-03T10:00:00Z", prerelease: true),
                       entry("3dec2026", date: "2026-12-03T11:00:00Z", draft: true)]
        let (client, transport) = makeClient([data(entries)])
        let selected = try await client.release(pinnedTag: nil, forceRemote: true)
        XCTAssertEqual(selected.tag, "2dec2026")
        let requests = await transport.requests
        XCTAssertEqual(requests.first?.url?.path, "/repos/xMasterX/all-the-plugins/releases")
        XCTAssertEqual(requests.count, 1)
    }

    func testManualPinIsNotReplacedByNewerAutoRelease() async throws {
        let old = entry("29nov2026", date: "2026-11-29T10:00:00Z")
        let (client, transport) = makeClient([try JSONSerialization.data(withJSONObject: old)])
        let selected = try await client.release(pinnedTag: "29nov2026", forceRemote: true)
        XCTAssertEqual(selected.tag, "29nov2026")
        let requests = await transport.requests
        XCTAssertEqual(requests.first?.url?.path,
                       "/repos/xMasterX/all-the-plugins/releases/tags/29nov2026")
    }

    func testRefreshInAutoPicksUpNewReleaseWithoutRestart() async throws {
        let (client, transport) = makeClient([
            data([entry("29nov2026", date: "2026-11-29T10:00:00Z")]),
            data([entry("2dec2026", date: "2026-12-02T20:00:00Z")]),
        ])
        let old = try await client.release(pinnedTag: nil)
        let new = try await client.release(pinnedTag: nil, forceRemote: true)
        XCTAssertEqual(old.tag, "29nov2026")
        XCTAssertEqual(new.tag, "2dec2026")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Cache-Control"), "no-cache, max-age=0")
    }

    func testPickerAndAutoUseSameSortedCatalog() async throws {
        let (client, transport) = makeClient([data([
            entry("29nov2026", date: "2026-11-29T10:00:00Z"),
            entry("2dec2026p2", date: "2026-12-02T20:00:00Z"),
            entry("2dec2026", date: "2026-12-02T20:00:00Z"),
        ])])
        let releases = try await client.available()
        let selected = try await client.release(pinnedTag: nil)
        XCTAssertEqual(releases.map(\.tag), ["2dec2026p2", "2dec2026", "29nov2026"])
        XCTAssertEqual(selected.tag, releases.first?.tag)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
    }

    func testIncompletePinnedReleaseFailsInsteadOfAdoptingEmptyCatalog() async throws {
        let partial = entry("2dec2026p2", date: "2026-12-02T21:00:00Z", complete: false)
        let (client, _) = makeClient([try JSONSerialization.data(withJSONObject: partial)])
        do {
            _ = try await client.release(pinnedTag: "2dec2026p2", forceRemote: true)
            XCTFail("Missing archives must not erase the current catalog")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .invalidJSON)
        }
    }

    func testEmptyOrMalformedOrInsecureCatalogFailsClosed() async throws {
        for content in [Data("[]".utf8), Data("{}".utf8), data([
            entry("bad", date: "invalid"),
            entry("insecure", date: "2026-12-02T20:00:00Z", scheme: "http"),
        ])] {
            let (client, _) = makeClient([content])
            do {
                _ = try await client.release(pinnedTag: nil, forceRemote: true)
                XCTFail("Invalid catalogs cannot supply an install release")
            } catch let error as GitHubAPIError {
                XCTAssertEqual(error, .invalidJSON)
            }
        }
    }

    private func makeClient(_ responses: [Data]) -> (CommunityPackCatalogClient, PackTransport) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CommunityPackCatalogTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let transport = PackTransport(responses)
        let api = GitHubAPIClient(cacheDirectory: directory, credentials: EmptyCredentials(),
                                  sender: { try await transport.send($0) })
        return (CommunityPackCatalogClient(apiClient: api), transport)
    }

    private func data(_ entries: [[String: Any]]) -> Data {
        try! JSONSerialization.data(withJSONObject: entries)
    }

    private func entry(_ tag: String, date: String, complete: Bool = true,
                       prerelease: Bool = false, draft: Bool = false,
                       scheme: String = "https") -> [String: Any] {
        let names = complete ? ["all-the-apps-base.zip", "all-the-apps-extra.zip"] : ["all-the-apps-base.zip"]
        return ["tag_name": tag, "published_at": date, "draft": draft, "prerelease": prerelease,
                "assets": names.map { ["name": $0,
                    "browser_download_url": "\(scheme)://github.com/xMasterX/all-the-plugins/releases/download/\(tag)/\($0)"] }]
    }
}

private struct EmptyCredentials: GitHubCredentialStoring {
    func readToken() throws -> String? { nil }
    func writeToken(_ token: String?) throws {}
}

private actor PackTransport {
    private var responses: [Data]
    private(set) var requests: [URLRequest] = []
    init(_ responses: [Data]) { self.responses = responses }
    func send(_ request: URLRequest) throws -> GitHubHTTPResponse {
        requests.append(request)
        guard !responses.isEmpty else { throw URLError(.resourceUnavailable) }
        return GitHubHTTPResponse(statusCode: 200, headers: [:], data: responses.removeFirst())
    }
}
