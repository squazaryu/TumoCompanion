#if DEBUG
import SwiftUI

@MainActor final class FlipperPanelQADevice: ObservableObject, FlipperPanelDevice {
    @Published var writes = 0
    let fails: Bool
    var value = FlipperPanelSnapshot(generation: 1, layout: .default, cycle: 0, panelEnabled: true, nativeDirty: false)
    init(fails: Bool) { self.fails = fails }
    func supported() async throws -> Bool { true }
    func open(session: String) async throws {}
    func read(session: String) async throws -> FlipperPanelSnapshot { value }
    func saveLayout(session: String, generation: UInt32, layout: FlipperPanelLayout) async throws -> FlipperPanelSnapshot {
        writes += 1
        if fails { throw FlipperPanelError.reloadRequired }
        guard generation == value.generation else { throw FlipperPanelError.reloadRequired }
        value = .init(generation: generation + 1, layout: layout, cycle: value.cycle, panelEnabled: true, nativeDirty: false)
        return value
    }
    func saveCycle(session: String, expected: Int, value: Int) async throws -> FlipperPanelSnapshot {
        writes += 1
        if fails { throw FlipperPanelError.reloadRequired }
        guard expected == self.value.cycle else { throw FlipperPanelError.reloadRequired }
        self.value = .init(generation: self.value.generation, layout: self.value.layout, cycle: value, panelEnabled: true, nativeDirty: false)
        return self.value
    }
    func close(session: String) async throws {}
}

@MainActor private final class FlipperPanelQABackup: FlipperPanelBackupStore {
    var value: FlipperPanelBackup?
    func load() -> FlipperPanelBackup? { value }
    func save(_ value: FlipperPanelBackup) -> Bool { self.value = value; return true }
}

@MainActor struct FlipperPanelQAView: View {
    @StateObject private var device: FlipperPanelQADevice
    @StateObject private var editor: FlipperPanelEditor
    init() {
        let device = FlipperPanelQADevice(fails: ProcessInfo.processInfo.arguments.contains("-panel-editor-failure-qa"))
        _device = StateObject(wrappedValue: device)
        _editor = StateObject(wrappedValue: FlipperPanelEditor(device: device, backup: FlipperPanelQABackup()))
    }
    var body: some View {
        NavigationStack { FlipperPanelSettingsView(model: editor) }
            .safeAreaInset(edge: .bottom) {
                Text("Synthetic writes: \(device.writes)").font(.caption)
                    .accessibilityIdentifier("panel-qa-writes")
            }
            .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-panel-editor-light-qa") ? .light : .dark)
            .dynamicTypeSize(ProcessInfo.processInfo.arguments.contains("-panel-editor-large-qa") ? .accessibility3 : .large)
    }
}
#endif
