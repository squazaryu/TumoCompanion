import SwiftUI

/// A titled card whose body collapses behind a tappable header (with an optional
/// summary accessory + chevron). Used for the "Needs attention" card, which should
/// only occupy screen space when there's genuinely something to act on.
struct CollapsibleCard<Content: View>: View {
    let title: String
    var systemImage: String? = nil
    var accessory: AnyView? = nil
    var contentSpacing: CGFloat
    var cardPadding: CGFloat
    @State private var expanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder var content: Content

    init(title: String, systemImage: String? = nil, accessory: AnyView? = nil,
         contentSpacing: CGFloat = 12, cardPadding: CGFloat = 16,
         startExpanded: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.accessory = accessory
        self.contentSpacing = contentSpacing
        self.cardPadding = cardPadding
        self._expanded = State(initialValue: startExpanded)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            Button { withAnimation(reduceMotion ? nil : .snappy) { expanded.toggle() } } label: {
                HStack(spacing: 6) {
                    CardHeading(title: title, systemImage: systemImage, accessory: accessory)
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .padding(.vertical, -min(8, cardPadding / 2))
            if expanded { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: cardPadding)
    }
}

/// A historical path isn't necessarily a file that can be removed. Use the
/// same assessment as the details screen instead of the raw candidate count.
struct CommunityRouteSummary {
    let text: String?
    let symbol: String

    init(_ assessments: [PluginRouteCleanupAssessment?]) {
        var removable = 0, review = 0, move = 0, recovery = 0, unchecked = 0
        for assessment in assessments {
            switch assessment {
            case .removable: removable += 1
            case .review: review += 1
            case .needsMigration: move += 1
            case .recovery: recovery += 1
            case .missing: break
            case nil: unchecked += 1
            }
        }
        let parts = [(removable, "to clean"), (review, "to review"), (move, "to move"),
                     (recovery, "to recover"), (unchecked, "unchecked")]
            .compactMap { count, title in count > 0 ? "\(count) \(title)" : nil }
        text = parts.isEmpty ? nil : parts.joined(separator: " · ")
        symbol = removable > 0 && parts.count == 1 ? "trash" : "doc.text.magnifyingglass"
    }
}

/// Unified update hub. Firmware releases, FW Packages, Community apps, and ESP32
/// Marauder releases share one combined verdict header and one Sources card. Each row
/// collapses its backend into a single badge; browsing and installation remain on the
/// dedicated source screen, so this dashboard never expands with catalog contents.
struct UpdatesView: View {
    @EnvironmentObject var ble: FlipperBLE
    @EnvironmentObject var transfer: TransferChannelStore
    @EnvironmentObject var updates: UpdatesCoordinator
    @State private var showHelp = false

    private var updater: PluginUpdater { updates.plugins }
    private var packages: TumoflipUpdater { updates.packages }
    private var firmware: FirmwareLibrary { updates.firmware }
    private var esp32: ESP32Updater { updates.esp32 }

    var body: some View {
        CardScroll(refreshAction: refreshSources) {
            headerView
            sourcesCard
            attentionCard
            moreCard
        }
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showHelp = true } label: {
                    Image(systemName: "questionmark.circle")
                }
                .accessibilityLabel("Updates help")
            }
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .onAppear {
            updates.refreshTransferRecovery()
            updates.loadIfNeeded(recoverPackages: hasFileChannel)
        }
        .onChange(of: ble.state) { _, state in updates.revalidateAfterReady(state) }
        .onChange(of: ble.serialOwner) { _, owner in
            updates.revalidateAfterSerialOwner(owner)
        }
        .sheet(isPresented: $showHelp) { UpdatesHelpView() }
    }

    private var hasFileChannel: Bool {
        transfer.activeChannel == .usb || ble.state == .ready || ble.state == .connected
    }

    /// Pull-to-refresh is deliberately a read-only operation. It refreshes all four
    /// catalogs and re-runs compatibility checks, but never stages, installs, cleans,
    /// or changes a file on the Flipper.
    private func refreshSources() async {
        guard !pluginBusy, !packages.busy, !firmware.busy, !esp32.busy else { return }
        await updater.check(forceRemote: true)
        await packages.reload(recover: hasFileChannel, forceRemote: true)
        await firmware.refreshAndWait()
        await esp32.refresh()
        await updater.validateCompatibility()
        await packages.validateCompatibility()
    }

    // MARK: - Header (single combined verdict, no card chrome)

    private var pluginChecking: Bool {
        switch updater.phase {
        case .fetching, .downloading, .scanning: return true
        default: return false
        }
    }

    private var pluginBusy: Bool {
        if updater.validating { return true }
        switch updater.phase {
        case .fetching, .downloading, .scanning, .installing, .cleaning, .verifying:
            return true
        default: return false
        }
    }

    private var packagesChecking: Bool {
        switch packages.phase {
        case .checking, .syncingCatalog, .downloading: return true
        default: return false
        }
    }

    private var esp32Checking: Bool {
        guard esp32.busy else { return false }
        let status = esp32.status?.lowercased() ?? ""
        return status.contains("checking") || status.contains("reading")
    }

    private var hasAttentionItems: Bool {
        if updates.interruptedTransfer?.state == .paused { return true }
        if updater.phase == .needsBaseline { return true }
        if updater.protectedAuditFailure != nil { return true }
        if updater.pendingProtectedReview.count > 0 { return true }
        if communityRouteSummary.text != nil { return true }
        if let vr = updater.verifyResult, !vr.ok { return true }
        if let warning = packages.firmwareRoute.warning, warning != .identityUnavailable { return true }
        if case .failed = packages.phase { return true }
        if case .failed = firmware.phase { return true }
        return false
    }

    /// True when the firmware source needs SOME action — either an update OR a fresh
    /// install. Mirrors `firmwareBadge`'s own up-to-date/not-installed split so the header
    /// sentence can never contradict the Sources row (e.g. row says "Not installed" while
    /// the header says "Everything is up to date").
    private var packagesNeedAction: Bool {
        guard packages.manifest != nil else { return false }
        // An independent baseline is a valid catalog with no package-owned FAPs.
        // It is reference metadata for firmware-owned files, not an install job.
        if packages.manifest?.isReferenceOnlyCatalog == true { return false }
        switch packages.overallStatus {
        case .updateAvailable, .notInstalled: return true
        case .upToDate, .empty: return false
        }
    }

    private var firmwareNeedsUpdate: Bool {
        guard let installed = firmware.installedVersion,
              let latest = firmware.visibleReleases.first?.version else { return false }
        return latest != installed
    }

    private var updateSourceNames: [String] {
        var result: [String] = []
        if firmwareNeedsUpdate { result.append("Firmware") }
        if packagesNeedAction { result.append("FW Packages") }
        if !updater.updates.isEmpty { result.append("Community apps") }
        if esp32.updateAvailable { result.append("ESP32") }
        return result
    }

    private var headerVerdict: (text: String, color: Color, showSpinner: Bool) {
        if pluginChecking || packagesChecking || firmware.busy || esp32Checking {
            return ("Checking for updates…", .secondary, true)
        }
        if hasAttentionItems { return ("Needs your attention", Theme.accent, false) }
        if updateSourceNames.count == 1, let source = updateSourceNames.first {
            return ("\(source) update available", Theme.accent, false)
        }
        if updateSourceNames.count > 1 {
            return ("Updates available from \(updateSourceNames.count) sources", Theme.accent, false)
        }
        if updater.tag.isEmpty && packages.manifest == nil && firmware.releases.isEmpty && esp32.latestTag == nil {
            return ("Choose a source", .secondary, false)
        }
        return ("Everything is up to date", Theme.success, false)
    }

    private var headerView: some View {
        AdaptivePair {
            HStack(spacing: 8) {
                if headerVerdict.showSpinner { ProgressView().controlSize(.small) }
                Text(headerVerdict.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(headerVerdict.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } trailing: {
            StatusPill(
                text: transfer.activeChannel.label,
                color: transfer.activeChannel == .usb ? Theme.info : .secondary,
                systemImage: transfer.activeChannel.systemImage
            )
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Sources

    private var pluginBadge: SourceBadge {
        if updater.phase == .needsBaseline { return .notChecked }
        if updater.tag.isEmpty { return .notChecked }
        return updater.updates.isEmpty ? .upToDate : .updatesAvailable(updater.updates.count)
    }

    private var packagesBadge: SourceBadge {
        guard packages.manifest != nil else { return .notChecked }
        if packages.manifest?.isReferenceOnlyCatalog == true { return .catalogReady }
        switch packages.overallStatus {
        case .upToDate: return .upToDate
        case .notInstalled: return .notInstalled
        case .empty: return .notChecked
        case .updateAvailable:
            let n = packages.groupStatus.values.filter { $0 == .updateAvailable }.count
            return .updatesAvailable(n, of: TumoflipManifest.knownGroups.count)
        }
    }

    private var firmwareLibraryBadge: SourceBadge {
        guard firmware.hasBeenOpened else { return .onDemand }
        if firmware.busy { return .checking }
        guard !firmware.releases.isEmpty else { return .notChecked }
        guard let installed = firmware.installedVersion else { return .notInstalled }
        if firmware.visibleReleases.first?.version == installed { return .upToDate }
        return .updatesAvailable(firmware.visibleReleases.count)
    }

    private var esp32Badge: SourceBadge {
        switch esp32.overviewState {
        case .checking:
            return .checking
        case .deviceUnavailable, .releaseUnavailable:
            return .notChecked
        case .noPackages:
            return .notInstalled
        case .update:
            let count = esp32.stagingBoards.filter { esp32.newVersion(for: $0) }.count
            return .updatesAvailable(count)
        case .latest:
            return .upToDate
        }
    }

    private var sourcesCard: some View {
        SectionCard(title: "Sources", systemImage: "shippingbox") {
            VStack(spacing: 14) {
                NavigationLink { FirmwareLibraryView(library: firmware) } label: {
                    SourceRow(icon: "memorychip.fill", tint: Theme.accent, title: "Firmware",
                              subtitle: "Stable and Dev releases",
                              badge: firmwareLibraryBadge, busy: firmware.busy)
                }
                .accessibilityIdentifier("updates-center-source-firmware")
                Divider()
                NavigationLink { TumoflipUpdaterView(updater: packages) } label: {
                    SourceRow(icon: "shippingbox.fill", tint: Theme.info, title: "FW Packages",
                              subtitle: packages.firmwareRoute.channel.packageLabel,
                              badge: packagesBadge, busy: packagesChecking)
                }
                .accessibilityIdentifier("updates-center-source-packages")
                Divider()
                NavigationLink { PluginUpdatesDetailView(updater: updater) } label: {
                    SourceRow(icon: "puzzlepiece.extension.fill", tint: Theme.indigo, title: "Community apps",
                              subtitle: communityRouteSummary.text ?? "Community Pack",
                              badge: pluginBadge, busy: pluginChecking)
                }
                .accessibilityIdentifier("updates-center-source-community")
                Divider()
                NavigationLink { ESP32FirmwareView(updater: esp32) } label: {
                    SourceRow(icon: "memorychip", tint: Theme.teal, title: "ESP32",
                              subtitle: "Marauder board firmware",
                              badge: esp32Badge, busy: esp32.busy)
                }
                .accessibilityIdentifier("updates-center-source-esp32")
            }
            .buttonStyle(.plain)
        }
    }

    private var communityRouteSummary: CommunityRouteSummary {
        CommunityRouteSummary(updater.pendingRouteCleanup.map { updater.cleanupAssessment(for: $0) })
    }

    // MARK: - Needs attention (conditional — only when something blocks normal flow)

    @ViewBuilder private var attentionCard: some View {
        if hasAttentionItems {
            CollapsibleCard(title: "Needs attention", systemImage: "exclamationmark.shield.fill", startExpanded: true) {
                VStack(spacing: 10) {
                    if let transfer = updates.interruptedTransfer,
                       transfer.state == .paused {
                        AttentionRow(
                            systemImage: "pause.circle.fill",
                            text: "\(transferKindLabel(transfer.kind)) transfer paused — reconnect and retry",
                            tint: Theme.warning
                        )
                    }
                    if updater.phase == .needsBaseline {
                        NavigationLink { PluginUpdatesDetailView(updater: updater) } label: {
                            AttentionRow(systemImage: "magnifyingglass", text: "Community apps — first sync needed", tint: Theme.info)
                        }
                    }
                    if !updater.protectedDeviceCheckReviews.isEmpty {
                        let n = updater.protectedDeviceCheckReviews.count
                        NavigationLink { ProtectedAppsView(updater: updater) } label: {
                            AttentionRow(systemImage: "checkmark.shield",
                                         text: "Check \(n) protected app\(n == 1 ? "" : "s") on device", tint: .secondary)
                        }
                    }
                    if !updater.protectedDeviceDiffReviews.isEmpty {
                        let n = updater.protectedDeviceDiffReviews.count
                        NavigationLink { ProtectedAppsView(updater: updater) } label: {
                            AttentionRow(systemImage: "lock.trianglebadge.exclamationmark",
                                         text: "\(n) protected app\(n == 1 ? "" : "s") to review", tint: Theme.accent)
                        }
                    }
                    if let routeText = communityRouteSummary.text {
                        NavigationLink { PluginUpdatesDetailView(updater: updater) } label: {
                            AttentionRow(
                                systemImage: communityRouteSummary.symbol,
                                text: "Community apps: \(routeText)",
                                tint: Theme.accent
                            )
                        }
                    }
                    if let failure = updater.protectedAuditFailure {
                        NavigationLink { ProtectedAppsView(updater: updater) } label: {
                            AttentionRow(
                                systemImage: "questionmark.shield",
                                text: failure.failureKind?.label ?? "AUDIT UNAVAILABLE",
                                tint: failure.failureKind == .invalid ? Theme.danger : Theme.accent)
                        }
                    }
                    if let vr = updater.verifyResult, !vr.ok {
                        NavigationLink { PluginUpdatesDetailView(updater: updater) } label: {
                            AttentionRow(systemImage: "exclamationmark.triangle.fill",
                                         text: "Last verify found \(vr.failed.count) issue\(vr.failed.count == 1 ? "" : "s")", tint: Theme.danger)
                        }
                    }
                    if case .failed(let msg) = packages.phase {
                        NavigationLink { TumoflipUpdaterView(updater: packages) } label: {
                            AttentionRow(systemImage: "exclamationmark.triangle.fill", text: "FW Packages: \(msg)", tint: Theme.danger)
                        }
                    }
                    if let warning = packages.firmwareRoute.warning, warning != .identityUnavailable {
                        NavigationLink { TumoflipUpdaterView(updater: packages) } label: {
                            AttentionRow(systemImage: "point.3.connected.trianglepath.dotted",
                                         text: "Firmware channel: \(warning.message)", tint: Theme.accent)
                        }
                    }
                    if case .failed(let message) = firmware.phase {
                        NavigationLink { FirmwareLibraryView(library: firmware) } label: {
                            AttentionRow(systemImage: "exclamationmark.triangle.fill",
                                         text: "Firmware library: \(message)", tint: Theme.danger)
                        }
                    }
                }
            }
        }
    }

    private func transferKindLabel(_ kind: TransferRecoveryKind) -> String {
        switch kind {
        case .firmware: return "Firmware"
        case .packages: return "FW Packages"
        case .communityApps: return "Community apps"
        case .esp32: return "ESP32"
        }
    }

    // MARK: - More (utility, trimmed — Firmware packages is now a Sources row, not a link here)

    private var moreCard: some View {
        SectionCard(title: "More", systemImage: "ellipsis.circle") {
            NavigationLink { ProtectedAppsView(updater: updater) } label: {
                navRow(icon: "lock.shield.fill", color: Theme.indigo, title: "Protected apps",
                       subtitle: protectedAppsSubtitle)
            }
            Divider()
            NavigationLink { HistoryView(updater: updater) } label: {
                navRow(icon: "clock.arrow.circlepath", color: .secondary, title: "Install history",
                       subtitle: "Past installs & updates")
            }
        }
        .buttonStyle(.plain)
    }

    private var protectedAppsSubtitle: String {
        if let failure = updater.protectedAuditFailure {
            return failure.failureKind?.label ?? "AUDIT UNAVAILABLE"
        }
        var parts = [
            "\(updater.builtInProtectedNames.count) built-in",
            "\(updater.customProtectedNames.count) custom",
        ]
        if !updater.protectedDeviceCheckReviews.isEmpty {
            parts.append("\(updater.protectedDeviceCheckReviews.count) to check")
        }
        if !updater.protectedDeviceDiffReviews.isEmpty {
            parts.append("\(updater.protectedDeviceDiffReviews.count) to review")
        }
        return parts.joined(separator: " · ")
    }

    /// Row label for a card NavigationLink — cards don't draw the List disclosure
    /// chevron, so we add icon + title + subtitle + chevron ourselves.
    private func navRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(.primary)
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Bottom action bar (combined — one bar, honest about two distinct transactions)

    private var firmwareSelectedCount: Int { packages.selectedPendingFileCount }

    @ViewBuilder private var actionBar: some View {
        let pluginN = updater.selectedCount
        // No install archive published yet for this release → nothing to install, even
        // though the manifest (and a default group selection) already loaded.
        let firmwareN = packages.hasPackageZip ? firmwareSelectedCount : 0
        if (pluginN > 0 || firmwareN > 0), !pluginBusy, !packages.busy {
            VStack(spacing: firmwareN > 0 && pluginN > 0 ? 6 : 0) {
                if firmwareN > 0 {
                    let firmwareBlocked = packages.validating ||
                        (packages.selectedRequiresCompatibilityIdentity && !packages.hasFreshCompatibilityIdentity)
                    if packages.selectedRequiresCompatibilityIdentity && !packages.hasFreshCompatibilityIdentity {
                        Label("Connect Flipper over BLE to validate apps before installing via \(transfer.activeChannel.label).",
                              systemImage: "antenna.radiowaves.left.and.right.slash")
                            .font(.caption2).foregroundStyle(Theme.danger)
                    }
                    installButton(title: "Install \(firmwareN) FW Package file\(firmwareN == 1 ? "" : "s")",
                                  blocked: firmwareBlocked) {
                        Task { await packages.install() }
                    }
                }
                if pluginN > 0 {
                    installButton(title: "Install \(pluginN) plugin file\(pluginN == 1 ? "" : "s")",
                                  blocked: ble.state != .ready || updater.validating) {
                        Task { await updater.install() }
                    }
                }
            }
            .padding()
            .background(.bar)
        }
    }

    private func installButton(title: String, blocked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "square.and.arrow.down.on.square").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
        .disabled(!hasFileChannel || blocked)
    }
}

/// Dedicated screen for managing protected (never-updated) apps. Audit results are
/// intentionally grouped into three user-facing states; tapping a row opens the full
/// provenance and compatibility detail in a bottom sheet rather than expanding every
/// row inline.
struct ProtectedAppsView: View {
    @ObservedObject var updater: PluginUpdater
    @State private var newExclusion = ""
    @State private var selectedDetail: ProtectedReviewDetail?
    @State private var pendingUnprotect: String?
    @State private var protectionFailure: String?

    var body: some View {
        List {
            if let failure = updater.protectedAuditFailure {
                Section {
                    ActionableErrorView(
                        title: failure.failureKind?.label ?? "AUDIT UNAVAILABLE",
                        message: failure.failure ?? "Protected-app audit could not be loaded.",
                        actionTitle: "Retry audit",
                        accessibilityIdentifier: "protected-app-audit-global-status",
                        tint: failure.failureKind == .notCurrent ? Theme.warning : Theme.danger,
                        systemImage: failure.failureKind == .notCurrent
                            ? "clock.badge.exclamationmark" : "exclamationmark.triangle.fill",
                        action: retryAudit
                    )
                }
            }

            statusSection(
                title: "Verified",
                items: verifiedDetails,
                footer: verifiedFooter
            )
            statusSection(
                title: "Needs review",
                items: needsReviewDetails,
                footer: needsReviewFooter
            )
            statusSection(
                title: "Missing",
                items: missingDetails,
                footer: "The protected Community Pack path is absent on this Flipper. Open a row for the expected path and choose Verify on device or install the matching protected package."
            )
            statusSection(
                title: "Unverified",
                items: unverifiedDetails,
                footer: "These rows cannot be classified for the connected firmware yet. No install, replacement, or removal is recommended from this state."
            )

            Section {
                ForEach(updater.builtInProtectedNames, id: \.self) { name in
                    let lifted = updater.isBuiltInUnprotected(name)
                    HStack {
                        Image(systemName: lifted ? "lock.open" : "lock.shield.fill")
                            .foregroundStyle(lifted ? Theme.accent : Theme.indigo).font(.caption)
                        Text(name).font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(lifted ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(lifted ? "unprotected" : "tumoflip")
                            .font(.caption2)
                            .foregroundStyle(lifted ? Theme.accent : .secondary)
                    }
                    .swipeActions(edge: .trailing) {
                        if lifted {
                            Button { updater.addExclusion(name) } label: {
                                Label("Re-protect", systemImage: "lock.shield")
                            }.tint(Theme.indigo)
                        } else {
                            Button(role: .destructive) { pendingUnprotect = name } label: {
                                Label("Unprotect", systemImage: "lock.open")
                            }
                        }
                    }
                }
            } header: {
                Text("Tumoflip protected")
            } footer: {
                Text("Built-in protections for tumoflip / locally-modified apps — normally skipped by all-the-plugins. Swipe a row to Unprotect it if you want all-the-plugins to manage that app; Re-protect anytime.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                if updater.customProtectedNames.isEmpty {
                    Text("No custom protected apps yet.")
                        .foregroundStyle(.secondary).font(.footnote)
                }
                ForEach(updater.customProtectedNames, id: \.self) { name in
                    HStack {
                        Image(systemName: "lock.fill").foregroundStyle(Theme.indigo).font(.caption)
                        Text(name).font(.system(.footnote, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { pendingUnprotect = name } label: {
                            Label("Unprotect", systemImage: "lock.open")
                        }
                    }
                }
            } header: {
                Text("Custom protected")
            } footer: {
                Text("Custom names are also skipped during automatic install. The Community apps screen still shows upstream differences for review. Swipe a custom row left to unprotect it.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Add protection") {
                HStack(spacing: 8) {
                    TextField("App name", text: $newExclusion, prompt: Text("App name (e.g. quac)"))
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .onSubmit { addCurrent() }
                        .accessibilityIdentifier("protection-name")
                        .tapToFocusField()
                    Button { addCurrent() } label: {
                        Image(systemName: "plus.circle.fill")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add protection")
                    .accessibilityIdentifier("protection-add")
                    .disabled(newExclusion.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .navigationTitle("Protected apps")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await updater.check(forceRemote: true) }
        .sheet(item: $selectedDetail) { detail in
            NavigationStack {
                ProtectedAppDetailSheet(detail: detail)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert(
            "Unprotect \(pendingUnprotect ?? "this app")?",
            isPresented: Binding(
                get: { pendingUnprotect != nil },
                set: { if !$0 { pendingUnprotect = nil } })) {
            Button("Unprotect", role: .destructive) {
                guard let name = pendingUnprotect else { return }
                pendingUnprotect = nil
                protectionFailure = ProtectedAppsSwipeAction.unprotect(name: name, updater: updater)
            }
            Button("Cancel", role: .cancel) { pendingUnprotect = nil }
        } message: {
            Text("all-the-plugins will be able to install or replace \(pendingUnprotect ?? "this app"). You can re-protect it later.")
        }
        .alert(
            "Couldn’t update protection",
            isPresented: Binding(
                get: { protectionFailure != nil },
                set: { if !$0 { protectionFailure = nil } })) {
            Button("OK", role: .cancel) { protectionFailure = nil }
        } message: {
            Text(protectionFailure ?? "")
        }
    }

    private var verifiedDetails: [ProtectedReviewDetail] {
        details { $0.status.isAudited }
    }

    private var missingDetails: [ProtectedReviewDetail] {
        details {
            $0.status == .needsReview && $0.item.deviceKnown && $0.item.deviceMD5 == nil
        }
    }

    private var needsReviewDetails: [ProtectedReviewDetail] {
        details {
            $0.status == .needsReview
                && !($0.item.deviceKnown && $0.item.deviceMD5 == nil)
        }
    }

    private var unverifiedDetails: [ProtectedReviewDetail] {
        details { $0.status == .unverified }
    }

    private func details(where predicate: (ProtectedReviewDetail) -> Bool) -> [ProtectedReviewDetail] {
        updater.protectedReviews
            .map(detail(for:))
            .filter(predicate)
    }

    private func detail(for item: ProtectedPluginReview) -> ProtectedReviewDetail {
        ProtectedReviewDetail(
            item: item,
            compatibility: updater.classification(item.remotePath),
            status: updater.protectedReviewStatus(item)
        )
    }

    private var verifiedFooter: String {
        let source = updater.protectedAuditResolution?.origin?.rawValue ?? "ledger"
        let tag = updater.protectedAuditResolution?.audit?.sourceTag ?? updater.tag
        return "Exact pack, source, route, and installed target bytes are covered by the centralized \(tag) audit (\(source)). Any change or incompatible metadata returns to Needs review automatically."
    }

    private var needsReviewFooter: String {
        return "These protected apps need a device check or a provenance review. Open a row for the exact path, API, target and MD5 values."
    }

    @ViewBuilder
    private func statusSection(
        title: String,
        items: [ProtectedReviewDetail],
        footer: String
    ) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { detail in
                    ProtectedReviewRow(
                        item: detail.item,
                        compatibility: detail.compatibility,
                        auditStatus: detail.status,
                        onTap: { selectedDetail = detail }
                    )
                }
            } header: {
                Text(title)
            } footer: {
                Text(footer)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func retryAudit() {
        Task { await updater.refreshProtectedAudit() }
    }

    private func addCurrent() {
        let name = newExclusion.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if updater.addExclusion(name) {
            newExclusion = ""
        }
    }
}

struct ProtectedReviewDetail: Identifiable {
    let item: ProtectedPluginReview
    let compatibility: FapCompatibilityState
    let status: ProtectedPluginReviewAuditStatus

    var id: String { item.id }
}

struct ProtectedAppDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let detail: ProtectedReviewDetail

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.cardSpacing) {
                SectionCard(title: "Verdict", systemImage: "checkmark.shield") {
                    HStack(spacing: 10) {
                        Image(systemName: statusIcon)
                            .font(.title3)
                            .foregroundStyle(statusColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(statusText)
                                .font(.headline)
                                .foregroundStyle(statusColor)
                            Text(statusExplanation)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                SectionCard(title: "Application", systemImage: "app.badge") {
                    detailRow("Name", detail.item.name)
                    detailRow("Pack", detail.item.pack)
                    detailRow("Source", detail.item.remotePath)
                    detailRow("Install target", detail.item.targetPath)
                    detailRow("Size", ByteCountFormatter.string(fromByteCount: Int64(detail.item.size), countStyle: .file))
                }

                SectionCard(title: "Integrity", systemImage: "number.circle") {
                    detailRow("Expected MD5", detail.item.newMD5)
                    detailRow("Device MD5", detail.item.deviceMD5 ?? "Not present")
                    if let metadata = detail.compatibility.metadata {
                        detailRow("Compatibility", "API \(metadata.apiVersionString) · target \(metadata.hardwareTarget)")
                    } else if let reason = detail.compatibility.reason {
                        detailRow("Compatibility", reason)
                    }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.vertical, Theme.pagePadding)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(detail.item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusText: String {
        switch detail.status {
        case .verified: return "Verified"
        case .sourceMatches: return "Source matches"
        case .intentionallyReplaced: return "Intentionally replaced"
        case .unverified: return "Unverified"
        case .needsReview:
            return detail.item.deviceKnown && detail.item.deviceMD5 == nil ? "Missing" : "Needs review"
        }
    }

    private var statusExplanation: String {
        switch detail.status {
        case .verified, .sourceMatches:
            return "The exact pack, route and device bytes are covered by the Tumoflip audit."
        case .intentionallyReplaced:
            return "The upstream app is intentionally replaced by the Tumoflip route."
        case .unverified:
            return "A fresh primary audit is unavailable, so no current byte-level verdict was produced and no file change is recommended."
        case .needsReview:
            return detail.item.deviceKnown && detail.item.deviceMD5 == nil
                ? "The expected protected path is not present on the device."
                : "The device, route or audit metadata needs a closer look."
        }
    }

    private var statusIcon: String {
        switch detail.status {
        case .verified, .sourceMatches, .intentionallyReplaced: return "checkmark.seal.fill"
        case .unverified: return "questionmark.shield.fill"
        case .needsReview:
            return detail.item.deviceKnown && detail.item.deviceMD5 == nil
                ? "minus.circle.fill" : "exclamationmark.shield.fill"
        }
    }

    private var statusColor: Color {
        switch detail.status {
        case .verified, .sourceMatches, .intentionallyReplaced: return Theme.success
        case .unverified: return .secondary
        case .needsReview:
            return detail.item.deviceKnown && detail.item.deviceMD5 == nil ? Theme.accent : Theme.danger
        }
    }
}

struct HistoryView: View {
    @ObservedObject var updater: PluginUpdater

    var body: some View {
        Group {
            if updater.history.isEmpty {
                ContentUnavailableView("No history yet", systemImage: "clock",
                    description: Text("Installs and updates will appear here."))
            } else {
                List {
                    ForEach(releaseTags, id: \.self) { tag in
                        Section(tag) {
                            ForEach(updater.history.filter { $0.tag == tag }) { rec in
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(rec.name).font(.subheadline)
                                        Text("\(rec.pack) · \(rec.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(rec.wasNew ? "NEW" : "UPD")
                                        .font(.caption2).bold()
                                        .foregroundStyle(rec.wasNew ? Theme.success : Theme.accent)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Install history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !updater.history.isEmpty {
                Button(role: .destructive) { updater.clearHistory() } label: { Text("Clear") }
            }
        }
    }

    private var releaseTags: [String] {
        var seen: [String] = []
        for r in updater.history where !seen.contains(r.tag) { seen.append(r.tag) }
        return seen
    }
}

/// A protected app that all-the-plugins also ships, with its on-device-vs-upstream
/// comparison status. Used by `ProtectedAppsView`'s "Needs review" section.
struct ProtectedReviewRow: View {
    let item: ProtectedPluginReview
    let compatibility: FapCompatibilityState
    let auditStatus: ProtectedPluginReviewAuditStatus
    let onTap: () -> Void

    private var isAudited: Bool { auditStatus.isAudited }
    private var isUnverified: Bool { auditStatus == .unverified }

    private var statusText: String {
        switch auditStatus {
        case .verified: return "VERIFIED"
        case .intentionallyReplaced: return "REPLACED"
        case .sourceMatches: return "MATCH"
        case .unverified: return "UNVERIFIED"
        case .needsReview:
            return item.deviceKnown ? (item.deviceMD5 == nil ? "MISSING" : "DIFF") : "CHECK"
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isAudited
                      ? "checkmark.seal.fill"
                      : (isUnverified || !item.deviceKnown ? "questionmark.circle.fill" : "lock.fill"))
                    .foregroundStyle(isAudited ? Theme.success : (isUnverified || !item.deviceKnown ? .secondary : Theme.accent))
                    .frame(width: 20)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.isRouted ? "\(item.category) -> \(item.targetCategory) (tumoflip route)" : "\(item.category) · \(item.pack)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let reason = compatibility.reason {
                        Text(reason)
                            .font(.caption2)
                            .foregroundStyle(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let metadata = compatibility.metadata {
                        Text("API \(metadata.apiVersionString) · target \(metadata.hardwareTarget)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(statusText)
                        .font(.caption2)
                        .bold()
                        .foregroundStyle(isAudited ? Theme.success : (isUnverified || !item.deviceKnown ? .secondary : Theme.accent))
                        .accessibilityIdentifier("protected-app-review-status-\(item.name)")
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("protected-app-row-\(item.name)")
    }
}

#if DEBUG
struct ProtectedAppsAuditQAView: View {
    @StateObject private var updater: PluginUpdater

    init(failureKind: ProtectedPluginAuditFailureKind? = nil) {
        let fixture: PluginUpdater
        switch failureKind {
        case .unavailable:
            fixture = PluginUpdater.protectedAuditUnavailableQAFixture()
        case .invalid:
            fixture = PluginUpdater.protectedAuditInvalidQAFixture()
        case .notCurrent:
            fixture = PluginUpdater.protectedAuditNotCurrentQAFixture()
        case nil:
            fixture = PluginUpdater.protectedAuditQAFixture()
        }
        _updater = StateObject(wrappedValue: fixture)
    }

    var body: some View {
        NavigationStack {
            ProtectedAppsView(updater: updater)
        }
    }
}
#endif


/// Applies an Unprotect action and reports a user-visible failure instead of
/// silently leaving the row unchanged when the updater refuses the mutation.
@MainActor
enum ProtectedAppsSwipeAction {
    static func unprotect(name: String, updater: PluginUpdater) -> String? {
        guard updater.removeExclusion(name) else {
            return "Could not update protection for \(name). Try again when no install is running."
        }
        return nil
    }
}
