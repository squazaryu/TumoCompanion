import Foundation

@MainActor final class FakePanelDevice: FlipperPanelDevice {
    var value = FlipperPanelSnapshot(generation: 1, layout: .default, cycle: 0, panelEnabled: true, nativeDirty: false)
    var supportedValue = true
    var writes = 0
    var closes = 0
    var opens = 0
    var failSave = false
    func supported() async throws -> Bool { supportedValue }
    func open(session: String) async throws { opens += 1 }
    func read(session: String) async throws -> FlipperPanelSnapshot { value }
    func saveLayout(session: String, generation: UInt32, layout: FlipperPanelLayout) async throws -> FlipperPanelSnapshot {
        writes += 1
        if failSave { throw FlipperPanelError.reloadRequired }
        precondition(generation == value.generation)
        value = .init(generation: generation + 1, layout: layout, cycle: value.cycle, panelEnabled: true, nativeDirty: false)
        return value
    }
    func saveCycle(session: String, expected: Int, value: Int) async throws -> FlipperPanelSnapshot {
        writes += 1
        if failSave { throw FlipperPanelError.reloadRequired }
        precondition(expected == self.value.cycle)
        self.value = .init(generation: self.value.generation, layout: self.value.layout, cycle: value, panelEnabled: true, nativeDirty: false)
        return self.value
    }
    func close(session: String) async throws { closes += 1 }
}

@MainActor final class MemoryPanelBackup: FlipperPanelBackupStore {
    var value: FlipperPanelBackup?
    func load() -> FlipperPanelBackup? { value }
    func save(_ value: FlipperPanelBackup) -> Bool { self.value = value; return true }
}

@main struct PanelEditorChecks {
    @MainActor static func main() async throws {
        let device = FakePanelDevice(), backup = MemoryPanelBackup()
        let editor = FlipperPanelEditor(device: device, backup: backup)
        await editor.probe()
        precondition(editor.supported == true && device.opens == 0 && device.writes == 0)
        await editor.open()
        precondition(editor.isOpen && !editor.needsReload && device.writes == 0)
        var layout = editor.layout
        precondition(layout.add(.time))
        editor.layout = layout
        editor.cycle = 15
        await editor.saveLayout()
        precondition(device.writes == 1 && editor.snapshot?.layout == layout && editor.cycle == 15)
        precondition(backup.value?.layout == .default && backup.value?.cycle == 0)
        await editor.saveCycle()
        precondition(device.writes == 2 && editor.snapshot?.cycle == 15)
        precondition(backup.value?.layout == .default && backup.value?.cycle == 0)
        editor.restoreBackup()
        precondition(editor.layout == .default && editor.cycle == 0 && device.writes == 2)
        device.failSave = true
        await editor.saveLayout()
        precondition(editor.needsReload && device.writes == 3)
        await editor.saveLayout()
        precondition(device.writes == 3)
        device.failSave = false
        await editor.reload()
        precondition(!editor.needsReload && editor.layout == device.value.layout)
        await editor.close()
        precondition(device.closes == 1 && !editor.isOpen)
        let unsupported = FakePanelDevice()
        unsupported.supportedValue = false
        let other = FlipperPanelEditor(device: unsupported, backup: MemoryPanelBackup())
        await other.open()
        precondition(!other.isOpen && unsupported.opens == 0 && unsupported.writes == 0)
        print("Panel editor state/confirmation/backup cases passed")
    }
}
