import SwiftUI
import UIKit

@MainActor struct FlipperPanelSettingsView: View {
    @StateObject private var model: FlipperPanelEditor
    @State private var previewPage: FlipperPanelPage = .status

    init(model: FlipperPanelEditor? = nil) {
        _model = StateObject(wrappedValue: model ?? FlipperPanelEditor(
            device: FlipperPanelLiveDevice(), backup: FlipperPanelDefaultsBackup()))
    }

    var body: some View {
        List {
            Section("Flipper editor") {
                if model.ownsSession {
                    Label("Editor open on Flipper", systemImage: "iphone")
                    Button("Reload from Flipper") { Task { await model.reload() } }
                        .disabled(model.busy)
                        .accessibilityIdentifier("panel-reload")
                } else {
                    Button("Open editor on Flipper") { Task { await model.open() } }
                        .disabled(model.busy || model.supported != true)
                        .accessibilityIdentifier("panel-open")
                    Text("Opens Desktop Settings on the device. Close any running app first.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if model.supported == false {
                    Text(FlipperPanelError.unsupported.localizedDescription)
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let message = model.message {
                    HStack(alignment: .firstTextBaseline) {
                        if model.needsReload {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .accessibilityHidden(true)
                        }
                        Text(message)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("panel-editor-message")
                    }
                    .font(.caption)
                    .foregroundStyle(model.needsReload ? Theme.warning : Color.secondary)
                }
                if model.busy { ProgressView("Working…") }
            }

            Section("Preview") {
                RowChoiceMenu(title: "Page", value: previewPage.title, selection: $previewPage) {
                    ForEach(model.layout.pages) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("panel-preview-picker")
                if let asset = model.layout.previewAsset(for: previewPage), let image = UIImage(named: asset) {
                    Image(uiImage: image).resizable().interpolation(.none).scaledToFit()
                        .colorMultiply(Color(red: 1, green: 0.51, blue: 0))
                        .accessibilityLabel("Sample \(previewPage.title) panel")
                        .accessibilityIdentifier("panel-native-preview")
                } else {
                    Text("Native preview is unavailable").font(.caption).foregroundStyle(.secondary)
                }
                Text("Sample values, not live measurements. The system status bar is not shown.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                ForEach(Array(model.layout.pages.enumerated()), id: \.element) { index, page in
                    AdaptivePair(spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: page.symbol)
                                .foregroundStyle(Theme.accent)
                                .accessibilityHidden(true)
                            Text(page.title)
                                .foregroundStyle(Color.primary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("panel-page-title-\(page.rawValue)")
                        }
                    } trailing: {
                        HStack(spacing: 8) {
                            Button { model.layout.move(page, to: index - 1) } label: {
                                Image(systemName: "chevron.up").frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .disabled(index == 0)
                            .accessibilityLabel("Move \(page.title) up")
                            Button { model.layout.move(page, to: index + 1) } label: {
                                Image(systemName: "chevron.down").frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .disabled(index + 1 == model.layout.pages.count)
                            .accessibilityLabel("Move \(page.title) down")
                            Button { model.layout.remove(page) } label: {
                                Image(systemName: "minus.circle").frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .disabled(model.layout.pages.count == 1)
                            .accessibilityLabel("Hide \(page.title)")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } header: { Text("Visible pages") }
              footer: { Text("Keep at least one page enabled. Short Left/Right and auto-switching use this order.") }
                .disabled(!model.isOpen || model.busy || model.needsReload)

            if model.layout.pages.count < 4 {
                Section("Hidden pages") {
                    ForEach(FlipperPanelPage.allCases.filter { !model.layout.pages.contains($0) }) { page in
                        Button { model.layout.add(page) } label: {
                            Label("Add \(page.title)", systemImage: "plus.circle")
                        }
                    }
                }.pickerStyle(.menu).disabled(!model.isOpen || model.busy || model.needsReload)
            }

            Section("Startup") {
                RowChoiceMenu(title: "Start page", value: model.layout.start.title,
                               selection: Binding(get: { model.layout.start }, set: { model.layout.selectStart($0) })) {
                    ForEach(model.layout.pages) { Text($0.title).tag($0) }
                }.disabled(!model.isOpen || model.busy || model.needsReload)
                    .accessibilityIdentifier("panel-start-picker")
                Button("Save layout") { Task { await model.saveLayout() } }
                    .disabled(!model.canSave || !model.hasLayoutChanges)
                    .accessibilityIdentifier("panel-save-layout")
                if model.snapshot?.panelEnabled == false {
                    Text("Panel mode is off. Enable it on Flipper in Settings → Desktop → Desktop view.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                RowChoiceMenu(title: "Interval",
                               value: model.cycle == 0 ? "Off" : "\(model.cycle) seconds",
                               selection: $model.cycle) {
                    ForEach(FlipperPanelWire.cycles, id: \.self) { value in
                        Text(value == 0 ? "Off" : "\(value) seconds").tag(value)
                    }
                }.disabled(!model.isOpen || model.busy || model.needsReload)
                    .accessibilityIdentifier("panel-cycle-picker")
                Button("Save interval") { Task { await model.saveCycle() } }
                    .disabled(!model.canSave || !model.hasCycleChanges)
                    .accessibilityIdentifier("panel-save-cycle")
            } header: { Text("Auto-switching") }
              footer: { Text("Pauses while locked, the screen is off or another app is open. Saving this section does not save a pending layout change.") }

            if model.canRestore {
                Section {
                    Button("Preview previous setup") { model.restoreBackup() }
                        .disabled(!model.isOpen || model.busy)
                        .accessibilityIdentifier("panel-restore-preview")
                    Text("Restores only a draft of panel preferences. It is not an SD-card backup and does not send anything until you save.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Flipper panels")
        .navigationBarBackButtonHidden(model.busy)
        .toolbar {
            if model.ownsSession {
                Button("Done") { Task { await model.close() } }.disabled(model.busy)
            }
        }
        .task { await model.probe() }
        .onDisappear { Task { await model.close() } }
        .onChange(of: model.layout.pages) { _, pages in
            if !pages.contains(previewPage) { previewPage = pages.first ?? .status }
        }
    }
}
