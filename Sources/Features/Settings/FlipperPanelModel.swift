import Foundation

enum FlipperPanelPage: Int, CaseIterable, Codable, Identifiable, Sendable {
    case status, energy, storage, time
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .status: return "Status"
        case .energy: return "Energy"
        case .storage: return "SD card"
        case .time: return "Time"
        }
    }
    var symbol: String {
        switch self {
        case .status: return "rectangle.split.3x1"
        case .energy: return "battery.75percent"
        case .storage: return "sdcard"
        case .time: return "clock"
        }
    }
}

struct FlipperPanelLayout: Codable, Equatable, Sendable {
    private(set) var pages: [FlipperPanelPage]
    private(set) var start: FlipperPanelPage
    static let `default` = try! Self(pages: [.status, .energy, .storage], start: .status)

    init(pages: [FlipperPanelPage], start: FlipperPanelPage) throws {
        self.pages = pages
        self.start = start
        guard isValid else { throw FlipperPanelError.invalidResponse }
    }

    private enum CodingKeys: String, CodingKey { case pages, start }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(pages: values.decode([FlipperPanelPage].self, forKey: .pages),
                      start: values.decode(FlipperPanelPage.self, forKey: .start))
    }

    var isValid: Bool {
        (1...4).contains(pages.count) && Set(pages).count == pages.count && pages.contains(start)
    }

    @discardableResult mutating func add(_ page: FlipperPanelPage) -> Bool {
        guard !pages.contains(page), pages.count < 4 else { return false }
        pages.append(page)
        return true
    }

    @discardableResult mutating func remove(_ page: FlipperPanelPage) -> Bool {
        guard pages.count > 1, let index = pages.firstIndex(of: page) else { return false }
        pages.remove(at: index)
        if start == page { start = pages[0] }
        return true
    }

    @discardableResult mutating func move(_ page: FlipperPanelPage, to position: Int) -> Bool {
        guard let previous = pages.firstIndex(of: page), pages.indices.contains(position) else { return false }
        pages.remove(at: previous)
        pages.insert(page, at: position)
        return true
    }

    @discardableResult mutating func selectStart(_ page: FlipperPanelPage) -> Bool {
        guard pages.contains(page) else { return false }
        start = page
        return true
    }

    var encodedPages: String {
        pages.map { String($0.rawValue) }.joined() + String(repeating: "x", count: 4 - pages.count)
    }

    func previewAsset(for page: FlipperPanelPage) -> String? {
        guard let position = pages.firstIndex(of: page) else { return nil }
        return "panel-\(page.rawValue)-\(position + 1)-\(pages.count)"
    }
}

struct FlipperPanelSnapshot: Equatable, Sendable {
    let generation: UInt32
    let layout: FlipperPanelLayout
    let cycle: Int
    let panelEnabled: Bool
    let nativeDirty: Bool
}

enum FlipperPanelError: LocalizedError {
    case unsupported, notReady, appBusy, invalidResponse, reloadRequired, localChanges
    var errorDescription: String? {
        switch self {
        case .unsupported: return "This firmware does not support the panel editor. Install the matching firmware and Desktop Settings resources first."
        case .notReady: return "Connect Flipper and wait for App Bridge v2 before opening the editor."
        case .appBusy: return "Close the current app on Flipper before opening the panel editor. No app was stopped."
        case .invalidResponse: return "Flipper returned invalid panel settings. Nothing was sent."
        case .reloadRequired: return "The save could not be confirmed. Reload the settings before making another change."
        case .localChanges: return "Finish the unsaved changes on Flipper before editing from the phone."
        }
    }
}

enum FlipperPanelWire {
    static let cycles = [0, 5, 10, 15, 30, 60]
    static let appID = "desktop_panels"

    static func validSession(_ value: String) -> Bool {
        value.utf8.count == 8 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        } && UInt32(value, radix: 16) != 0
    }

    static func session(_ value: String) throws -> Data {
        guard validSession(value) else { throw FlipperPanelError.invalidResponse }
        return Data(value.utf8)
    }

    static func layout(session: String, generation: UInt32, layout: FlipperPanelLayout) throws -> Data {
        guard validSession(session), layout.isValid else { throw FlipperPanelError.invalidResponse }
        return Data("\(session):\(generation):\(layout.encodedPages):\(layout.start.rawValue)".utf8)
    }

    static func cycle(session: String, expected: Int, value: Int) throws -> Data {
        guard validSession(session), cycles.contains(expected), cycles.contains(value) else {
            throw FlipperPanelError.invalidResponse
        }
        return Data("\(session):\(expected):\(value)".utf8)
    }

    static func decode(_ data: Data) throws -> FlipperPanelSnapshot {
        guard data.count <= 160, let text = String(data: data, encoding: .ascii) else {
            throw FlipperPanelError.invalidResponse
        }
        var fields: [String: String] = [:]
        for pair in text.split(separator: ";", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, fields[String(parts[0])] == nil else {
                throw FlipperPanelError.invalidResponse
            }
            fields[String(parts[0])] = String(parts[1])
        }
        guard fields["schema"] == "1", let rawGeneration = fields["gen"],
              !rawGeneration.isEmpty, rawGeneration.utf8.allSatisfy({ (48...57).contains($0) }),
              let generation = UInt32(rawGeneration), let encoded = fields["pages"], encoded.utf8.count == 4,
              let rawStart = fields["start"], rawStart.count == 1,
              let startIndex = Int(rawStart), let start = FlipperPanelPage(rawValue: startIndex),
              let rawCycle = fields["cycle"], cycles.map(String.init).contains(rawCycle),
              let cycle = Int(rawCycle),
              let mode = fields["mode"], ["0", "1"].contains(mode),
              let dirty = fields["dirty"], ["0", "1"].contains(dirty) else {
            throw FlipperPanelError.invalidResponse
        }
        var pages: [FlipperPanelPage] = []
        var hidden = false
        for character in encoded.utf8 {
            if character == 120 { hidden = true; continue }
            guard !hidden, character >= 48, character <= 51,
                  let page = FlipperPanelPage(rawValue: Int(character - 48)) else {
                throw FlipperPanelError.invalidResponse
            }
            pages.append(page)
        }
        return FlipperPanelSnapshot(generation: generation,
            layout: try FlipperPanelLayout(pages: pages, start: start), cycle: cycle,
            panelEnabled: mode == "1", nativeDirty: dirty == "1")
    }
}
