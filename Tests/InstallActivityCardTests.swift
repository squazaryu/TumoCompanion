import SwiftUI
import UIKit
import XCTest
import UnleashedShared
@testable import UnleashedCompanion

@MainActor
final class InstallActivityCardTests: XCTestCase {
    func testRenderedBarActuallyShowsHalfRatherThanAFullPlaceholder() throws {
        let state = InstallActivityAttributes.ContentState(
            current: 5_000, total: 10_000, detail: "one.fap", phase: .running, unit: .work
        )
        let renderer = ImageRenderer(content:
            InstallActivityCard(title: "Firmware packages", state: state)
                .environment(\.colorScheme, .dark).frame(width: 320).background(Color.black)
        )
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.uiImage?.cgImage)
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let filled = (0..<height).map { y in
            (0..<width).filter { x in
                let i = 4 * (y * width + x)
                return pixels[i] > 180 && pixels[i + 1] > 60 && pixels[i + 1] < 225 && pixels[i + 2] < 80
            }.count
        }.max() ?? 0
        let fractionOfFullWidth = Double(filled) / Double(width)
        XCTAssertGreaterThan(fractionOfFullWidth, 0.40)
        XCTAssertLessThan(fractionOfFullWidth, 0.55)
    }

    func testActualLockScreenCardFitsSmallAndLargePhoneWidths() throws {
        let cases: [(String, InstallActivityAttributes.ContentState)] = [
            ("Community Pack", .init(current: 8_000_000, total: 32_000_000, detail: "all-the-apps-extra.zip", phase: .running, unit: .bytes, stage: .downloading)),
            ("Community Apps", .init(current: 1_000, total: 2_000, detail: "nested-plugin-with-long-name.fal", phase: .running, unit: .files, stage: .installing)),
            ("Firmware packages", .init(current: 5_000, total: 10_000, detail: "Uploading desktop_settings.fap · 70%", phase: .running, unit: .work, stage: .installing)),
            ("Tumoflip firmware", .init(current: 2_500_000, total: 10_000_000, detail: "resources.ths", phase: .running, unit: .bytes, stage: .staging)),
            ("Firmware packages", .init(current: 1_200, total: 0, detail: "tumoflip-packages.zip", phase: .running, unit: .bytes, stage: .downloading)),
            ("Tumoflip firmware", .init(current: 0, total: 0, detail: "Checking SHA-256 and archive", phase: .running, unit: .indeterminate, stage: .verifying)),
        ]
        for width in [320.0, 393.0] {
            for (index, item) in cases.enumerated() {
                let card = InstallActivityCard(title: item.0, state: item.1)
                    .environment(\.colorScheme, .dark)
                    .environment(\.dynamicTypeSize, .large)
                    .frame(width: width).background(Color.black)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                XCTAssertEqual(image.size.width, width, accuracy: 1)
                XCTAssertLessThanOrEqual(image.size.height, 160, "Live Activity content may be clipped by iOS")
                let attachment = XCTAttachment(image: image)
                attachment.name = "install-live-\(Int(width))-\(index)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    func testCompactCounterFitsWithoutRawThousands() throws {
        let state = InstallActivityAttributes.ContentState(
            current: 5_000, total: 10_000, detail: "file", phase: .running, unit: .work
        )
        let text = Text(state.compactProgressText).font(.caption2).monospacedDigit()
        let renderer = ImageRenderer(content: text)
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertLessThanOrEqual(image.size.width, 45)
        XCTAssertEqual(state.compactProgressText, "50%")
    }
}

final class InstallDownloadProgressDelegateTests: XCTestCase {
    func testUnknownLengthAndCompletionHaveBoundedReportsWithoutNetwork() {
        let clock = ProgressClock()
        let samples = ProgressSamples()
        let delegate = InstallDownloadProgressDelegate(report: { samples.add($0, $1) }, now: { clock.value })
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.downloadTask(with: URL(string: "https://example.invalid/not-started")!)
        func send(_ written: Int64, _ total: Int64) {
            delegate.urlSession(session, downloadTask: task, didWriteData: 1,
                                totalBytesWritten: written, totalBytesExpectedToWrite: total)
        }
        send(0, -1)
        send(100, -1)
        clock.advance(0.3)
        send(500, -1)
        send(500, 1_000)
        send(600, 1_000)
        send(1_000, 1_000)
        send(1_000, 1_000)
        XCTAssertEqual(samples.values.map { $0.0 }, [0, 500, 500, 1_000])
        XCTAssertEqual(samples.values.map { $0.1 }, [0, 0, 1_000, 1_000])
    }
}

private final class ProgressClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 100)
    var value: Date { lock.lock(); defer { lock.unlock() }; return date }
    func advance(_ seconds: TimeInterval) { lock.lock(); defer { lock.unlock() }; date.addTimeInterval(seconds) }
}

private final class ProgressSamples: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [(Int64, Int64)] = []
    var values: [(Int64, Int64)] { lock.lock(); defer { lock.unlock() }; return stored }
    func add(_ a: Int64, _ b: Int64) { lock.lock(); defer { lock.unlock() }; stored.append((a, b)) }
}
