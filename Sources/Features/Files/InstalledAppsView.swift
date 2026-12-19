import SwiftUI
import Combine

enum AppSort: String, CaseIterable, Identifiable {
    case name = "Name", size = "Size"
    var id: String { rawValue }
}

enum InstalledAppsReadState {
    case idle, loading, complete, partial, failed

    var showsEmptyResults: Bool { self == .complete }

    func navigationTitle(count: Int) -> String {
        self == .complete ? "Installed (\(count))" : "Installed"
    }
}

/// Both Installed views inspect the same immediate category folders. Never
/// turn an interrupted or incomplete listing into a definitive zero.
struct InstalledAppsSnapshot {
    let files: [FlipperFile]
    let state: InstalledAppsReadState

    @MainActor
    static func read(list: (String) async throws -> [FlipperFile]) async throws -> Self {
        try Task.checkCancellation()
        let folders: [FlipperFile]
        do {
            folders = try await list("/ext/apps")
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return Self(files: [], state: .failed)
        }

        var files: [FlipperFile] = []
        var state: InstalledAppsReadState = .complete
        for folder in folders where folder.isDirectory {
            try Task.checkCancellation()
            do {
                let entries = try await list(folder.path)
                files += entries.filter { !$0.isDirectory && $0.name.lowercased().hasSuffix(".fap") }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                state = .partial
            }
        }
        try Task.checkCancellation()
        return Self(files: files, state: state)
    }
}

@MainActor
final class InstalledAppsViewModel: ObservableObject {
    @Published var apps: [FlipperFile] = []
    @Published private(set) var readState: InstalledAppsReadState = .idle
    @Published var query = ""
    @Published var sort: AppSort = .name

    private let storage = FlipperStorage()
    private var cancellable: AnyCancellable?

    init() {
        // Auto-sync: when an app is installed/updated or any file is written or
        // deleted on the Flipper, refresh the list (debounced to coalesce the
        // many writes of a multi-app pack install).
        cancellable = FlipperStorage.didChange
            .debounce(for: .seconds(1.5), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard FlipperBLE.shared.state == .ready else { return }
                Task { await self?.load() }
            }
    }

    func load() async {
        guard readState != .loading, !Task.isCancelled else { return }
        readState = .loading
        defer { if readState == .loading { readState = .idle } }
        do {
            let snapshot = try await InstalledAppsSnapshot.read { try await storage.list($0) }
            apps = snapshot.files
            readState = snapshot.state
        } catch is CancellationError {
            return
        } catch {
            readState = .failed
        }
    }

    var sorted: [FlipperFile] {
        let base = query.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
        switch sort {
        case .name: return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .size: return base.sorted { $0.size > $1.size }
        }
    }
}

/// Flat, searchable list of everything installed under /ext/apps.
/// Note: Flipper's filesystem doesn't store per-file modification times, so we
/// can't sort by "install date" — use the Updates → history for that instead.
struct InstalledAppsView: View {
    @EnvironmentObject var ble: FlipperBLE
    @StateObject private var vm = InstalledAppsViewModel()

    var body: some View {
        Group {
            if ble.state != .ready {
                ContentUnavailableView("Not connected", systemImage: "questionmark.app.dashed",
                    description: Text("Connect to a Flipper on the Home tab."))
            } else {
                List {
                    Section {
                        Picker("Sort", selection: $vm.sort) {
                            ForEach(AppSort.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Section {
                        let matches = vm.sorted
                        if vm.readState == .loading {
                            LoadingStateView(title: "Loading installed apps…")
                        } else if vm.readState == .failed || vm.readState == .partial {
                            Label(vm.readState == .failed
                                  ? "Could not read installed apps. Pull down to retry."
                                  : "Some folders could not be read. Pull down to retry.",
                                  systemImage: "exclamationmark.triangle")
                                .font(.footnote)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if vm.readState.showsEmptyResults && matches.isEmpty {
                            if vm.query.isEmpty {
                                ContentUnavailableView("No installed apps found", systemImage: "square.grid.2x2")
                            } else {
                                ContentUnavailableView.search(text: vm.query)
                            }
                        }
                        ForEach(matches) { f in row(f) }
                    }
                }
                .searchable(text: $vm.query, prompt: "Search installed apps")
                .refreshable { await vm.load() }
            }
        }
        .navigationTitle(ble.state == .ready ? vm.readState.navigationTitle(count: vm.apps.count) : "Installed")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: ble.state) { if ble.state == .ready, vm.apps.isEmpty { await vm.load() } }
    }

    private func row(_ f: FlipperFile) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "app.badge")
                .foregroundStyle(Theme.success)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(f.name.replacingOccurrences(of: ".fap", with: ""))
                    .fixedSize(horizontal: false, vertical: true)
                let size = ByteCountFormatter.string(fromByteCount: Int64(f.size), countStyle: .file)
                Text("\(category(f)) · \(size)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func category(_ f: FlipperFile) -> String {
        (((f.path as NSString).deletingLastPathComponent) as NSString).lastPathComponent
    }
}
