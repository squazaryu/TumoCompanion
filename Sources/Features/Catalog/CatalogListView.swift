import SwiftUI

/// The catalog API has no real popularity signal (its `downloads` field is always 0
/// on the public endpoint), so "Featured" — the catalog's own curated picks — stands
/// in for "popular" here instead of a fake/no-op sort. Defaults to `.recent` so the
/// screen opens on fresh apps rather than the (currently one-item) featured list.
enum CatalogSort: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case all = "All"
    case featured = "Featured"
    case installed = "Installed"
    var id: String { rawValue }
}

@MainActor
final class CatalogListViewModel: ObservableObject {
    @Published var categories: [CatalogCategory] = []
    @Published var apps: [CatalogApplication] = []
    @Published var query = ""
    @Published var selectedCategory: CatalogCategory?
    @Published var sort: CatalogSort = .recent
    @Published var loading = false
    @Published var errorMessage: String?
    @Published private(set) var installedRead: InstalledAppsReadState = .idle

    /// The Installed tab already has its catalog on hand. Its controls must
    /// filter that list, not re-read every device folder on each keystroke.
    var visibleApps: [CatalogApplication] {
        guard sort == .installed else { return apps }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return apps.filter { app in
            if let category = selectedCategory, category.id != app.categoryID { return false }
            return term.isEmpty || app.currentVersion.name.localizedStandardContains(term)
                || app.alias.localizedStandardContains(term)
        }
    }

    private let client = FlipperCatalogClient.shared
    private let storage = FlipperStorage()
    private var searchTask: Task<Void, Never>?
    /// Bumped on every reload() call; a response only commits if it's still the
    /// newest request in flight, so an out-of-order (slower, earlier) response can't
    /// clobber a faster, more recent one (e.g. debounced search racing a category tap).
    private var generation = 0

    /// First load: categories + a default browse.
    func load() async {
        if categories.isEmpty {
            categories = (try? await client.categories())?.sorted { $0.applications > $1.applications } ?? []
        }
        await reload()
    }

    func select(_ category: CatalogCategory?) {
        selectedCategory = (selectedCategory == category) ? nil : category
        searchTask?.cancel()
        guard sort != .installed else { return }
        Task { await reload() }
    }

    func selectSort(_ sort: CatalogSort) {
        if self.sort != sort && (self.sort == .installed || sort == .installed) {
            generation += 1
            installedRead = .idle
            apps = []
            errorMessage = nil
            loading = true
        }
        self.sort = sort
        searchTask?.cancel()
        Task { await reload() }
    }

    /// Debounces keystrokes so we don't fire a request per character.
    func scheduleSearch() {
        searchTask?.cancel()
        guard sort != .installed else { return }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    func reload() async {
        generation += 1
        let thisGeneration = generation
        loading = true; errorMessage = nil

        if sort == .installed && FlipperBLE.shared.state != .ready {
            apps = []
            installedRead = .idle
            errorMessage = "Connect to a Flipper to see installed apps."
            loading = false
            return
        }

        do {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let result: [CatalogApplication]
            if sort == .installed {
                let snapshot = try await InstalledAppsSnapshot.read { try await storage.list($0) }
                guard thisGeneration == generation else { return }
                installedRead = snapshot.state
                if installedRead == .failed {
                    apps = []
                    errorMessage = "Could not read installed apps. Pull down to retry."
                    loading = false
                    return
                }
                result = try await installedApplications(files: snapshot.files)
            } else if trimmed.isEmpty && selectedCategory == nil && sort == .featured {
                // Featured is a fixed curated list (no query/category params
                // server-side); any active search or category filter takes
                // precedence over it, handled by the branch below.
                result = try await client.featured()
            } else {
                result = try await client.applications(
                    query: trimmed.isEmpty ? nil : trimmed,
                    categoryID: selectedCategory?.id,
                    sortBy: sort == .all ? .name : .updatedAt,
                    ascending: sort == .all)
            }
            guard thisGeneration == generation else { return }
            apps = result
            loading = false
        } catch is CancellationError {
            guard thisGeneration == generation else { return }
            loading = false
        } catch {
            guard thisGeneration == generation else { return }
            apps = []
            errorMessage = "Couldn't reach the Flipper app catalog: \(error.localizedDescription)"
            loading = false
        }
    }

    /// Cross-references what's actually on the connected Flipper's SD against the
    /// catalog: list every installed .fap's filename stem, then match it against
    /// each app's `alias` (the same string the install path is built from). The
    /// catalog only has ~400 apps total, comfortably under the API's 500-item cap,
    /// so one full fetch (rather than one request per installed file) covers it.
    private func installedApplications(files: [FlipperFile]) async throws -> [CatalogApplication] {
        let installedAliases = Set(files.map { CatalogInstallPolicy.appStem($0.name) })
        guard !installedAliases.isEmpty else { return [] }
        let all = try await client.applications(sortBy: .name, ascending: true, limit: 500)
        return all.filter { installedAliases.contains($0.alias.lowercased()) }
    }

    func category(for app: CatalogApplication) -> CatalogCategory? {
        categories.first { $0.id == app.categoryID }
    }
}

/// The official Flipper app catalog (catalog.flipperzero.one), browsable and
/// installable from its own screen — mirrors the "App Store" section of the
/// official Flipper mobile app.
struct CatalogListView: View {
    @EnvironmentObject var ble: FlipperBLE
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var vm = CatalogListViewModel()

    private var sortPicker: some View {
        Picker("Sort", selection: Binding(
            get: { vm.sort },
            set: { vm.selectSort($0) }
        )) {
            ForEach(CatalogSort.allCases) { Text($0.rawValue).tag($0) }
        }
    }

    var body: some View {
        List {
            Section {
                if dynamicTypeSize.isAccessibilitySize {
                    sortPicker.pickerStyle(.menu)
                } else {
                    ViewThatFits(in: .horizontal) {
                        sortPicker.pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                        sortPicker.pickerStyle(.menu)
                    }
                    .frame(maxWidth: .infinity)
                }

                if !vm.categories.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(vm.categories) { categoryChip($0) }
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowSeparator(.hidden)
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)

            Section {
                if vm.sort == .installed, vm.installedRead == .partial, !vm.loading, vm.errorMessage == nil {
                    Label("Some folders could not be read. Pull down to retry.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if vm.loading && vm.apps.isEmpty {
                    LoadingStateView(title: "Loading apps…")
                } else if let error = vm.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if vm.visibleApps.isEmpty && (vm.sort != .installed || vm.installedRead.showsEmptyResults) {
                    if vm.sort == .installed && vm.apps.isEmpty {
                        ContentUnavailableView("No catalog matches", systemImage: "square.grid.2x2",
                            description: Text("No installed apps could be matched to this catalog."))
                    } else {
                        ContentUnavailableView("No apps found", systemImage: "square.grid.2x2",
                            description: Text("Try a different search or category."))
                    }
                } else {
                    ForEach(vm.visibleApps) { app in
                        NavigationLink {
                            CatalogAppDetailView(app: app, category: vm.category(for: app))
                        } label: {
                            appRow(app)
                        }
                    }
                }
            } header: {
                if let cat = vm.selectedCategory {
                    Text(cat.name)
                } else if !vm.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("Results")
                } else {
                    Text(vm.sort.rawValue)
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $vm.query, prompt: "Search apps")
        .onChange(of: vm.query) { _, _ in vm.scheduleSearch() }
        .navigationTitle("Apps Market")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await vm.reload() }
        .task { if vm.apps.isEmpty { await vm.load() } }
        .task(id: ble.state) { if vm.sort == .installed { await vm.reload() } }
    }

    private func categoryChip(_ category: CatalogCategory) -> some View {
        let selected = vm.selectedCategory == category
        return Button { vm.select(category) } label: {
            HStack(spacing: 6) {
                if selected {
                    Image(systemName: "checkmark").font(.caption.weight(.bold))
                } else {
                    Circle().fill(category.tint).frame(width: 8, height: 8)
                }
                Text(category.name).font(.subheadline.weight(.medium))
                Text("\(category.applications)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(
                (selected ? category.tint.opacity(0.16) : Color(.tertiarySystemFill)),
                in: Capsule())
            .overlay(Capsule().strokeBorder(category.tint.opacity(selected ? 0.5 : 0), lineWidth: 1))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.name)
        .accessibilityValue("\(category.applications) apps")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Clears this category filter" : "Filters apps by category")
    }

    private func appRow(_ app: CatalogApplication) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: app.currentVersion.iconURI)) { image in
                // Catalog icons are monochrome 10x10 bitmaps (black pixels on a
                // transparent background, mirroring the Flipper's own 1-bit screen).
                // Template rendering makes them adapt to light/dark automatically;
                // .interpolation(.none) keeps the upscale crisp instead of blurring
                // a tiny pixel-art source into a smudge.
                image.resizable().interpolation(.none).renderingMode(.template)
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(.primary)
            } placeholder: {
                Color.clear
            }
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(app.currentVersion.name).font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.currentVersion.shortDescription)
                    .font(.footnote).foregroundStyle(.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                HStack(spacing: 6) {
                    if let cat = vm.category(for: app) {
                        Circle().fill(cat.tint).frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text("\(cat.name) · v\(app.currentVersion.version)")
                    } else {
                        Text("v\(app.currentVersion.version)")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
