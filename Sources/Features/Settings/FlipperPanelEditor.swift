import Foundation
import Combine

@MainActor protocol FlipperPanelDevice {
    func supported() async throws -> Bool
    func open(session: String) async throws
    func read(session: String) async throws -> FlipperPanelSnapshot
    func saveLayout(session: String, generation: UInt32, layout: FlipperPanelLayout) async throws -> FlipperPanelSnapshot
    func saveCycle(session: String, expected: Int, value: Int) async throws -> FlipperPanelSnapshot
    func close(session: String) async throws
}

/// Cosmetic preferences only, not an SD backup or a replayable write transaction.
struct FlipperPanelBackup: Codable, Equatable {
    let layout: FlipperPanelLayout
    let cycle: Int
    var isValid: Bool { layout.isValid && FlipperPanelWire.cycles.contains(cycle) }
}

@MainActor protocol FlipperPanelBackupStore {
    func load() -> FlipperPanelBackup?
    func save(_ value: FlipperPanelBackup) -> Bool
}

@MainActor final class FlipperPanelDefaultsBackup: FlipperPanelBackupStore {
    private let defaults: UserDefaults
    private let key = "desktop.panels.previous.v1"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func load() -> FlipperPanelBackup? {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(FlipperPanelBackup.self, from: data), value.isValid else { return nil }
        return value
    }
    func save(_ value: FlipperPanelBackup) -> Bool {
        guard value.isValid, let data = try? JSONEncoder().encode(value) else { return false }
        defaults.set(data, forKey: key)
        return load() == value
    }
}

@MainActor final class FlipperPanelEditor: ObservableObject {
    @Published var layout = FlipperPanelLayout.default
    @Published var cycle = 0
    @Published private(set) var snapshot: FlipperPanelSnapshot?
    @Published private(set) var supported: Bool?
    @Published private(set) var busy = false
    @Published private(set) var isOpen = false
    @Published private(set) var ownsSession = false
    @Published private(set) var needsReload = false
    @Published private(set) var message: String?

    private let device: any FlipperPanelDevice
    private let backup: any FlipperPanelBackupStore
    private var session: String?
    private var backedUp = false
    private var closeRequested = false

    init(device: any FlipperPanelDevice, backup: any FlipperPanelBackupStore) {
        self.device = device
        self.backup = backup
    }

    var canSave: Bool { isOpen && snapshot != nil && !busy && !needsReload }
    var hasLayoutChanges: Bool { snapshot.map { $0.layout != layout } ?? false }
    var hasCycleChanges: Bool { snapshot.map { $0.cycle != cycle } ?? false }
    var canRestore: Bool { backup.load() != nil }

    func probe() async {
        await perform(reloadOnError: false) {
            self.supported = try await self.device.supported()
        }
    }

    func open() async {
        guard !ownsSession else { await reload(); return }
        await perform(reloadOnError: false) {
            let available = try await self.device.supported()
            self.supported = available
            guard available else { throw FlipperPanelError.unsupported }
            var nonce: String
            repeat { nonce = String(UUID().uuidString.prefix(8)) } while !FlipperPanelWire.validSession(nonce)
            try await self.device.open(session: nonce)
            self.session = nonce
            self.ownsSession = true
            self.backedUp = false
            let value = try await self.device.read(session: nonce)
            try self.accept(value, preserveLayout: false, preserveCycle: false)
            self.isOpen = true
            self.needsReload = false
        }
    }

    func reload() async {
        guard let session else { return }
        await perform(reloadOnError: true) {
            let value = try await self.device.read(session: session)
            try self.accept(value, preserveLayout: false, preserveCycle: false)
            self.isOpen = true
            self.needsReload = false
        }
    }

    func saveLayout() async {
        guard canSave, hasLayoutChanges, let previous = snapshot, let session else { return }
        let desired = layout
        let preserveCycle = hasCycleChanges
        await perform(reloadOnError: true) {
            guard desired.isValid else { throw FlipperPanelError.invalidResponse }
            try self.savePrevious(previous)
            let value = try await self.device.saveLayout(session: session,
                generation: previous.generation, layout: desired)
            guard value.layout == desired else { throw FlipperPanelError.reloadRequired }
            try self.accept(value, preserveLayout: false, preserveCycle: preserveCycle)
            self.message = "Layout saved. Tap Done to return to the desktop."
        }
    }

    func saveCycle() async {
        guard canSave, hasCycleChanges, let previous = snapshot, let session else { return }
        let desired = cycle
        let preserveLayout = hasLayoutChanges
        await perform(reloadOnError: true) {
            guard FlipperPanelWire.cycles.contains(desired) else { throw FlipperPanelError.invalidResponse }
            try self.savePrevious(previous)
            let value = try await self.device.saveCycle(session: session, expected: previous.cycle, value: desired)
            guard value.cycle == desired else { throw FlipperPanelError.reloadRequired }
            try self.accept(value, preserveLayout: preserveLayout, preserveCycle: false)
            self.message = "Interval saved. Tap Done to return to the desktop."
        }
    }

    func restoreBackup() {
        guard !busy, isOpen, let previous = backup.load() else { return }
        layout = previous.layout
        cycle = previous.cycle
        message = "Previous preferences loaded into the preview. Save each section to apply."
    }

    func close() async {
        if busy { closeRequested = true; return }
        guard let session else { return }
        busy = true
        do {
            try await device.close(session: session)
        } catch {
            message = "Close the editor on Flipper if it is still open. \(error.localizedDescription)"
        }
        self.session = nil
        ownsSession = false
        isOpen = false
        snapshot = nil
        busy = false
    }

    private func accept(_ value: FlipperPanelSnapshot, preserveLayout: Bool, preserveCycle: Bool) throws {
        guard value.layout.isValid, FlipperPanelWire.cycles.contains(value.cycle) else {
            throw FlipperPanelError.invalidResponse
        }
        guard !value.nativeDirty else { throw FlipperPanelError.localChanges }
        snapshot = value
        if !preserveLayout { layout = value.layout }
        if !preserveCycle { cycle = value.cycle }
    }

    private func savePrevious(_ previous: FlipperPanelSnapshot) throws {
        guard !backedUp else { return }
        guard backup.save(.init(layout: previous.layout, cycle: previous.cycle)) else {
            throw FlipperPanelError.reloadRequired
        }
        backedUp = true
    }

    private func perform(reloadOnError: Bool, _ body: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        message = nil
        do { try await body() }
        catch {
            message = error.localizedDescription
            if reloadOnError { needsReload = true }
        }
        busy = false
        if closeRequested {
            closeRequested = false
            await close()
        }
    }
}
