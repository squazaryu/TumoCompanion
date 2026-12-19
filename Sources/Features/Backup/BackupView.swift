import SwiftUI

struct BackupView: View {
    private enum FolderReadState { case idle, loading, complete, failed }

    @EnvironmentObject var ble: FlipperBLE
    @StateObject private var bk = FlipperBackup()
    @State private var folders: [String] = []
    @State private var folderRead: FolderReadState = .idle
    @State private var selected: Set<String> = []
    @State private var shareItem: ShareImage?           // reuse the share wrapper (URL)
    @State private var restoreTarget: URL?
    @State private var deleteTarget: URL?

    var body: some View {
        CardScroll {
            if ble.state != .ready {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent)
                    Text("Connect to a Flipper to back up.")
                        .font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(tint: Theme.accent)
            }

            SectionCard(title: "Folders to back up", systemImage: "folder") {
                if folderRead == .loading {
                    LoadingStateView(title: "Loading folders…", compact: true)
                } else if folders.isEmpty && ble.state == .ready {
                    if folderRead == .complete {
                        Text("No folders available.")
                            .foregroundStyle(.secondary).font(.footnote)
                    } else {
                        if folderRead == .failed {
                            Label("Could not read the SD folders.", systemImage: "exclamationmark.triangle")
                                .font(.footnote)
                        }
                        Button("Load folders") { Task { await loadFolders() } }
                            .disabled(bk.running)
                    }
                } else if folders.isEmpty {
                    Text("Connect to see folders.")
                        .foregroundStyle(.secondary).font(.footnote)
                }
                ForEach(folders, id: \.self) { f in
                    Button { toggle(f) } label: {
                        HStack {
                            Image(systemName: selected.contains(f) ? "checkmark.square.fill" : "square")
                                .foregroundStyle(selected.contains(f) ? Theme.accent : .secondary)
                            Text(f).foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(f)
                    .accessibilityAddTraits(selected.contains(f) ? .isSelected : [])
                }
                Text("The apps and update folders are not selected by default.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SectionCard(title: "Create backup", systemImage: "arrow.down.circle") {
                PillButton(title: bk.running ? "Working…" : "Back up now", systemImage: "arrow.down.circle") {
                    Task {
                        do {
                            try await bk.backup(folders: Array(selected), stamp: stamp())
                        } catch {
                            // FlipperBackup publishes the specific failure next to this button.
                        }
                    }
                }
                .disabled(ble.state != .ready || bk.running || selected.isEmpty)
                if let s = bk.status {
                    HStack(alignment: .top) {
                        if bk.running { ProgressView().controlSize(.small) }
                        Text(s).font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            SectionCard(title: "Backups (\(bk.backups.count))", systemImage: "externaldrive") {
                if bk.backups.isEmpty {
                    Text("No backups yet.").foregroundStyle(.secondary).font(.footnote)
                }
                ForEach(Array(bk.backups.enumerated()), id: \.element) { index, url in
                    backupRow(url)
                    NavigationLink {
                        BackupCapturesHomeView(url: url)
                    } label: {
                        Label("Recover one recording as a new copy", systemImage: "doc.badge.arrow.up")
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44)
                    }.disabled(bk.running)
                    if index < bk.backups.count - 1 { Divider().opacity(0.4) }
                }
            }
        }
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareItem) { ActivityView(items: [$0.url]) }
        .alert("Delete this backup?", isPresented: Binding(
            get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }
        ), presenting: deleteTarget) { url in
            Button("Delete backup", role: .destructive) {
                guard !bk.running, bk.backups.contains(url) else { return }
                bk.delete(url)
            }
            Button("Cancel", role: .cancel) {}
        } message: { url in
            Text("This removes \(url.lastPathComponent) from this iPhone. Files on the Flipper are not affected.")
        }
        .alert("Restore this backup?", isPresented: Binding(
            get: { restoreTarget != nil }, set: { if !$0 { restoreTarget = nil } })) {
            Button("Restore", role: .destructive) {
                if let u = restoreTarget {
                    Task {
                        do {
                            try await bk.restore(u)
                        } catch {
                            // FlipperBackup keeps the restore error visible in status.
                        }
                    }
                }
                restoreTarget = nil
            }
            Button("Cancel", role: .cancel) { restoreTarget = nil }
        } message: {
            Text("The backup will be checked before writing. Existing files with the same path will be overwritten.")
        }
        .task { bk.refreshBackups() }
        .task(id: ble.state) { await loadFolders() }
    }

    private func loadFolders() async {
        guard ble.state == .ready, folders.isEmpty, folderRead != .loading,
              !bk.running, restoreTarget == nil else { return }
        folderRead = .loading
        defer { if folderRead == .loading { folderRead = .idle } }
        do {
            let names = try await bk.requiredTopLevelFolders()
            guard !Task.isCancelled, ble.state == .ready else { return }
            folders = names
            selected = Set(names.filter { !FlipperBackup.excludedDefaults.contains($0) })
            folderRead = .complete
        } catch {
            guard !Task.isCancelled, ble.state == .ready else { return }
            folderRead = .failed
        }
    }

    private func backupRow(_ url: URL) -> some View {
        let name = url.deletingPathExtension().lastPathComponent
        return VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.system(.footnote, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
            Text(sizeString(url)).font(.caption).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                backupActions(url, name: name).fixedSize(horizontal: true, vertical: false)
                backupActions(url, name: name).labelStyle(.iconOnly)
            }
        }
    }

    private func backupActions(_ url: URL, name: String) -> some View {
        HStack(spacing: 16) {
            Button { shareItem = ShareImage(url: url) } label: {
                Label("Share", systemImage: "square.and.arrow.up").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Share backup \(name)")
            Button { restoreTarget = url } label: {
                Label("Restore", systemImage: "arrow.up.circle").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Restore backup \(name)")
            .disabled(ble.state != .ready || bk.running || folderRead == .loading)
            Button(role: .destructive) { deleteTarget = url } label: {
                Label("Delete", systemImage: "trash").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Delete backup \(name)")
            .disabled(bk.running)
        }
        .buttonStyle(.borderless)
        .font(.subheadline)
    }

    private func toggle(_ f: String) {
        if selected.contains(f) { selected.remove(f) } else { selected.insert(f) }
    }

    private func stamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmm"; return f.string(from: Date())
    }

    private func sizeString(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}
