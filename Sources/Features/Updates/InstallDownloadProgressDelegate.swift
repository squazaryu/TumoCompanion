import Foundation

/// Transport-only progress. UI throttling/lifetime is owned by its activity run.
/// Never treats an absent Content-Length (-1) as a known zero-byte download.
final class InstallDownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let report: @Sendable (Int64, Int64) -> Void
    private let lock = NSLock()
    private let now: @Sendable () -> Date
    private let minimumInterval: TimeInterval
    private var lastReport = Date.distantPast
    private var lastWritten: Int64 = -1
    private var lastExpected: Int64 = -1

    init(
        report: @escaping @Sendable (Int64, Int64) -> Void,
        minimumInterval: TimeInterval = 0.25,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.report = report
        self.minimumInterval = max(0, minimumInterval)
        self.now = now
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let written = max(0, totalBytesWritten)
        let expected = max(0, totalBytesExpectedToWrite)
        lock.lock()
        let date = now()
        let boundary = lastWritten < 0 || expected != lastExpected ||
            (expected > 0 && written >= expected && lastWritten < expected)
        let send = boundary || date.timeIntervalSince(lastReport) >= minimumInterval
        if send {
            lastReport = date
            lastWritten = written
            lastExpected = expected
        }
        lock.unlock()
        if send { report(written, expected) }
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {}
}
