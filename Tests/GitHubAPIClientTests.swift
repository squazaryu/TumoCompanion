import Foundation
import XCTest
@testable import UnleashedCompanion

final class GitHubAPIClientTests: XCTestCase {
    private let url = URL(string: "https://api.github.com/repos/squazaryu/tumoflip/releases?per_page=100")!

    func testFreshCacheAvoidsDuplicateRequestAndPersistsAcrossClients() async throws {
        let directory = temporaryDirectory()
        let transport = StubTransport([
            .success(response(200, data: json("v1"), headers: ["ETag": "\"one\""])),
        ])
        let firstClient = client(directory: directory, transport: transport)

        let first = try await firstClient.data(from: url)
        let second = try await firstClient.data(from: url)
        let secondClient = client(directory: directory, transport: transport)
        let restored = try await secondClient.data(from: url)

        XCTAssertEqual(first.source, .network)
        XCTAssertEqual(second.source, .freshCache)
        XCTAssertEqual(restored.source, .freshCache)
        XCTAssertEqual(first.data, second.data)
        XCTAssertEqual(first.data, restored.data)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
    }

    func testForcedRefreshBypassesFreshCacheAndRevalidatesWithServer() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("29nov2026"), headers: ["ETag": "\"old\""])),
            .success(response(200, data: json("2dec2026"))),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)
        _ = try await client.data(from: url)

        let refreshed = try await client.data(from: url, forceRemote: true)

        XCTAssertEqual(refreshed.data, json("2dec2026"))
        XCTAssertEqual(refreshed.source, .network)
        let requests = await transport.recordedRequests()
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.last?.cachePolicy, .reloadIgnoringLocalAndRemoteCacheData)
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Cache-Control"), "no-cache, max-age=0")
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Pragma"), "no-cache")
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "If-None-Match"), "\"old\"")
    }

    func testClockRollbackCannotMakeAnExplicitRecheckUseCachedData() async throws {
        for forced in [false, true] {
            let clock = TestClock(Date(timeIntervalSince1970: 1000))
            let transport = StubTransport([
                .success(response(200, data: json("29nov2026"))),
                .success(response(200, data: json("2dec2026"))),
            ])
            let client = client(directory: temporaryDirectory(), clock: clock, transport: transport)
            _ = try await client.data(from: url)
            clock.advance(by: -60)
            let refreshed = try await client.data(from: url, maxAge: forced ? nil : 0,
                                                   allowStaleOnError: false, forceRemote: forced)
            XCTAssertEqual(refreshed.data, json("2dec2026"))
            let count = await transport.requestCount()
            XCTAssertEqual(count, 2)
        }
    }

    func testForcedRefreshDoesNotReportOfflineCacheAsSuccessfulRefresh() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("29nov2026"))),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)
        _ = try await client.data(from: url)
        do {
            _ = try await client.data(from: url, forceRemote: true)
            XCTFail("A manual refresh must report the failed recheck, not pretend the old catalog is current")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .transportFailure)
        }
        let retained = try await client.data(from: url)
        XCTAssertEqual(retained.data, json("29nov2026"), "Keep the last good catalog for offline viewing")
    }

    func testForcedRefreshAcceptsServerValidated304WithoutRedownloadingJSON() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("2dec2026"), headers: ["ETag": "\"latest\""])),
            .success(response(304)),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)
        _ = try await client.data(from: url)
        let refreshed = try await client.data(from: url, forceRemote: true)
        XCTAssertEqual(refreshed.source, .revalidatedCache)
        XCTAssertEqual(refreshed.data, json("2dec2026"))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
    }

    func testConcurrentForcedRefreshesShareOnlyTheirOwnNetworkRequest() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("2dec2026"))),
        ], delayNanoseconds: 50_000_000)
        let client = client(directory: temporaryDirectory(), transport: transport)
        async let first = client.data(from: url, forceRemote: true)
        async let second = client.data(from: url, forceRemote: true)
        let results = try await [first, second]
        XCTAssertEqual(results.map(\.data), [json("2dec2026"), json("2dec2026")])
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
    }

    func testOlderInFlightResponseCannotOverwriteForcedRefresh() async throws {
        let transport = HeldFirstTransport(old: response(200, data: json("29nov2026")),
                                           new: response(200, data: json("2dec2026")))
        let directory = temporaryDirectory()
        let credentials = MemoryGitHubCredentialStore()
        let client = GitHubAPIClient(cacheDirectory: directory, credentials: credentials,
                                     sender: { try await transport.send($0) })
        let initial = Task { try await client.data(from: self.url) }
        await transport.waitForRequests(1)
        let refresh = Task { try await client.data(from: self.url, forceRemote: true) }
        await transport.waitForRequests(2)
        let count = await transport.requestCount()
        // Always release the first task, even if coalescing is broken.
        if count < 2 { await transport.releaseFirst() }
        let refreshed = try await refresh.value
        await transport.releaseFirst()
        _ = try await initial.value
        let cached = try await client.data(from: url)
        let restoredClient = GitHubAPIClient(cacheDirectory: directory, credentials: credentials,
                                             sender: { try await transport.send($0) })
        let restored = try await restoredClient.data(from: url)
        XCTAssertEqual(count, 2)
        XCTAssertEqual(refreshed.data, json("2dec2026"))
        XCTAssertEqual(cached.data, refreshed.data)
        XCTAssertEqual(restored.data, refreshed.data)
    }

    func testExpiredCacheRevalidatesWithETagAndAccepts304() async throws {
        let directory = temporaryDirectory()
        let clock = TestClock(Date(timeIntervalSince1970: 1_000))
        let transport = StubTransport([
            .success(response(200, data: json("v1"), headers: ["ETag": "\"catalog-v1\""])),
            .success(response(304, data: Data())),
        ])
        let client = client(directory: directory, clock: clock, transport: transport)

        let first = try await client.data(from: url)
        clock.advance(by: 61)
        let second = try await client.data(from: url)

        XCTAssertEqual(first.source, .network)
        XCTAssertEqual(second.source, .revalidatedCache)
        XCTAssertEqual(first.data, second.data)
        let requests = await transport.recordedRequests()
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests[1].value(forHTTPHeaderField: "If-None-Match"), "\"catalog-v1\"")
        XCTAssertEqual(requests[1].value(forHTTPHeaderField: "User-Agent"), "TumoCompanion")
        XCTAssertEqual(requests[1].value(forHTTPHeaderField: "X-GitHub-Api-Version"), "2022-11-28")
    }

    func testConnectedAccountAddsBearerToken() async throws {
        let credentials = MemoryGitHubCredentialStore(token: "gho_test_token")
        let transport = StubTransport([
            .success(response(200, data: json("v1"))),
        ])
        let client = client(
            directory: temporaryDirectory(),
            credentials: credentials,
            transport: transport
        )

        _ = try await client.data(from: url)

        let requests = await transport.recordedRequests()
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer gho_test_token")
    }

    func testUnauthorizedResponseDeletesCredentialAndFailsClosed() async throws {
        let credentials = MemoryGitHubCredentialStore(token: "gho_expired")
        let transport = StubTransport([
            .success(response(401)),
        ])
        let client = client(
            directory: temporaryDirectory(),
            credentials: credentials,
            transport: transport
        )

        do {
            _ = try await client.data(from: url)
            XCTFail("Expected authentication failure")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .authenticationExpired)
        }
        XCTAssertNil(try credentials.readToken())
    }

    func testRateLimitReturnsLastValidatedCatalog() async throws {
        let directory = temporaryDirectory()
        let clock = TestClock(Date(timeIntervalSince1970: 1_000))
        let transport = StubTransport([
            .success(response(200, data: json("v1"))),
            .success(response(403, headers: ["X-RateLimit-Reset": "2000"])),
        ])
        let client = client(directory: directory, clock: clock, transport: transport)

        let first = try await client.data(from: url)
        clock.advance(by: 61)
        let fallback = try await client.data(from: url)

        XCTAssertEqual(fallback.source, .staleCache)
        XCTAssertEqual(fallback.data, first.data)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
    }

    func testTransportFailureReturnsLastValidatedCatalog() async throws {
        let directory = temporaryDirectory()
        let clock = TestClock(Date(timeIntervalSince1970: 1_000))
        let transport = StubTransport([
            .success(response(200, data: json("v1"))),
            .failure(URLError(.timedOut)),
        ])
        let client = client(directory: directory, clock: clock, transport: transport)

        _ = try await client.data(from: url)
        clock.advance(by: 61)
        let fallback = try await client.data(from: url)

        XCTAssertEqual(fallback.source, .staleCache)
        XCTAssertEqual(fallback.data, json("v1"))
    }

    func testSecuritySensitiveRecheckRejectsStaleCatalogOnTransportFailure() async throws {
        let directory = temporaryDirectory()
        let transport = StubTransport([
            .success(response(200, data: json("v1"))),
            .failure(URLError(.timedOut)),
        ])
        let client = client(directory: directory, transport: transport)

        _ = try await client.data(from: url)
        do {
            _ = try await client.data(
                from: url,
                maxAge: 0,
                allowStaleOnError: false
            )
            XCTFail("A pre-install recheck must not use stale catalog bytes")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .transportFailure)
        }
    }

    func testTransportFailureWithoutCacheIsActionable() async throws {
        let transport = StubTransport([
            .failure(URLError(.notConnectedToInternet)),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)

        do {
            _ = try await client.data(from: url)
            XCTFail("Expected transport failure")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .transportFailure)
            XCTAssertFalse(error.localizedDescription.contains("NSURLError"))
        }
    }

    func testRateLimitWithoutCacheReportsResetTime() async throws {
        let transport = StubTransport([
            .success(response(429, headers: ["X-RateLimit-Reset": "2000"])),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)

        do {
            _ = try await client.data(from: url)
            XCTFail("Expected rate-limit failure")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .rateLimited(resetAt: Date(timeIntervalSince1970: 2_000)))
            XCTAssertFalse(error.localizedDescription.contains("NSURLError"))
        }
    }

    func testForcedRateLimitReportsFailureWithoutDiscardingLastCatalog() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("29nov2026"))),
            .success(response(429, headers: ["Retry-After": "60"])),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)
        _ = try await client.data(from: url)
        do {
            _ = try await client.data(from: url, forceRemote: true)
            XCTFail("Rate limiting is not a successful manual recheck")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .rateLimited(resetAt: Date(timeIntervalSince1970: 1060)))
        }
        let last = try await client.data(from: url)
        XCTAssertEqual(last.data, json("29nov2026"))
    }

    func testInvalidAndOversizedForcedResponsesDoNotReplaceValidatedCache() async throws {
        for (content, expected) in [(Data("invalid".utf8), GitHubAPIError.invalidJSON),
                                    (Data(repeating: 0x20, count: 8 * 1024 * 1024 + 1), .responseTooLarge)] {
            let transport = StubTransport([
                .success(response(200, data: json("29nov2026"))),
                .success(response(200, data: content)),
            ])
            let client = client(directory: temporaryDirectory(), transport: transport)
            _ = try await client.data(from: url)
            do {
                _ = try await client.data(from: url, forceRemote: true)
                XCTFail("Invalid network data cannot become the refreshed catalog")
            } catch let error as GitHubAPIError { XCTAssertEqual(error, expected) }
            let retained = try await client.data(from: url)
            XCTAssertEqual(retained.data, json("29nov2026"))
        }
    }

    func testServerFailureOnForcedRefreshIsNotHiddenByCache() async throws {
        let transport = StubTransport([
            .success(response(200, data: json("29nov2026"))),
            .success(response(503)),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)
        _ = try await client.data(from: url)
        do {
            _ = try await client.data(from: url, forceRemote: true)
            XCTFail("Server failure must remain visible")
        } catch let error as GitHubAPIError { XCTAssertEqual(error, .httpStatus(503)) }
    }

    func testEveryRefreshErrorHasAnActionableDescription() {
        for error in [GitHubAPIError.invalidResponse, .invalidJSON, .responseTooLarge,
                      .transportFailure, .authenticationExpired, .rateLimited(resetAt: nil),
                      .rateLimited(resetAt: Date(timeIntervalSince1970: 1000)), .httpStatus(503)] {
            XCTAssertFalse(error.localizedDescription.isEmpty)
            XCTAssertFalse(error.localizedDescription.contains("NSURLError"))
        }
    }

    func testNonRateLimit403IsReportedAsHTTPFailure() async throws {
        let transport = StubTransport([
            .success(response(403, data: Data("forbidden".utf8))),
        ])
        let client = client(directory: temporaryDirectory(), transport: transport)

        do {
            _ = try await client.data(from: url)
            XCTFail("Expected HTTP failure")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .httpStatus(403))
        }
    }

    func testConcurrentIdenticalRequestsAreCoalesced() async throws {
        let transport = StubTransport(
            [.success(response(200, data: json("v1")))],
            delayNanoseconds: 100_000_000
        )
        let client = client(directory: temporaryDirectory(), transport: transport)

        async let first = client.data(from: url)
        async let second = client.data(from: url)
        let firstValue = try await first
        let secondValue = try await second

        XCTAssertEqual(firstValue.data, secondValue.data)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
    }

    func testRejectsNonGitHubAPIHostBeforeTransport() async throws {
        let transport = StubTransport([])
        let client = client(directory: temporaryDirectory(), transport: transport)

        do {
            _ = try await client.data(from: URL(string: "https://example.com/releases")!)
            XCTFail("Expected invalid response")
        } catch let error as GitHubAPIError {
            XCTAssertEqual(error, .invalidResponse)
        }
        let count = await transport.requestCount()
        XCTAssertEqual(count, 0)
    }

    private func client(
        directory: URL,
        clock: TestClock = TestClock(Date(timeIntervalSince1970: 1_000)),
        credentials: any GitHubCredentialStoring = MemoryGitHubCredentialStore(),
        transport: StubTransport
    ) -> GitHubAPIClient {
        GitHubAPIClient(
            cacheDirectory: directory,
            defaultMaxAge: 60,
            now: { clock.now },
            credentials: credentials,
            sender: { request in try await transport.send(request) }
        )
    }

    private func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitHubAPIClientTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func json(_ value: String) -> Data {
        Data("{\"tag_name\":\"\(value)\"}".utf8)
    }

    private func response(
        _ status: Int,
        data: Data = Data(),
        headers: [String: String] = [:]
    ) -> GitHubHTTPResponse {
        GitHubHTTPResponse(statusCode: status, headers: headers, data: data)
    }
}

private final class MemoryGitHubCredentialStore: GitHubCredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func readToken() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    func writeToken(_ token: String?) throws {
        lock.lock()
        self.token = token
        lock.unlock()
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ value: Date) {
        self.value = value
    }

    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        value = value.addingTimeInterval(interval)
        lock.unlock()
    }
}

private actor StubTransport {
    private var responses: [Result<GitHubHTTPResponse, Error>]
    private var requests: [URLRequest] = []
    private let delayNanoseconds: UInt64

    init(
        _ responses: [Result<GitHubHTTPResponse, Error>],
        delayNanoseconds: UInt64 = 0
    ) {
        self.responses = responses
        self.delayNanoseconds = delayNanoseconds
    }

    func send(_ request: URLRequest) async throws -> GitHubHTTPResponse {
        requests.append(request)
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        guard !responses.isEmpty else {
            throw URLError(.resourceUnavailable)
        }
        return try responses.removeFirst().get()
    }

    func requestCount() -> Int { requests.count }
    func recordedRequests() -> [URLRequest] { requests }
}

private actor HeldFirstTransport {
    private let old: GitHubHTTPResponse
    private let new: GitHubHTTPResponse
    private var count = 0
    private var first: CheckedContinuation<GitHubHTTPResponse, Never>?

    init(old: GitHubHTTPResponse, new: GitHubHTTPResponse) {
        self.old = old
        self.new = new
    }

    func send(_ request: URLRequest) async throws -> GitHubHTTPResponse {
        count += 1
        if count == 1 {
            return await withCheckedContinuation { first = $0 }
        }
        return new
    }

    func requestCount() -> Int { count }

    func waitForRequests(_ expected: Int) async {
        for _ in 0..<100 {
            if count >= expected { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    func releaseFirst() {
        let continuation = first
        first = nil
        continuation?.resume(returning: old)
    }
}
