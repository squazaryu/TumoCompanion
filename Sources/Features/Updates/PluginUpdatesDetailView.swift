import SwiftUI

/// Detail screen for the "Community apps" source (all-the-plugins). Reached by tapping
/// its row in the unified Updates "Sources" list — this is the only place the per-file
/// diff list (potentially 50-300+ rows) is allowed to render, keeping the parent
/// dashboard's height constant regardless of how large the pending diff is.
struct PluginUpdatesDetailView: View {
    @EnvironmentObject var ble: FlipperBLE
    @EnvironmentObject var transfer: TransferChannelStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var updater: PluginUpdater
    @State private var showReleasePicker = false
    @State private var expandedCategories: Set<String> = []   // collapsed by default
    @State private var incompatibleExpanded = false
    @State private var showHelp = false
    @State private var showCleanupConfirmation = false
    @State private var cleanupConfirmedPaths: Set<String> = []
    @State private var detailsDrawerExpanded = false
    private static let cleanupHistoryLimit = 12

    var body: some View {
        CardScroll(refreshAction: refreshCommunityApps) {
            communityStatusCard
            communityOverviewCard
            communityActionBar

            // Keep only the folder tab's collapsed footprint in the page.
            // Release selection and long app lists slide over the overview.
            Color.clear.frame(height: BottomFolderMetrics.reservedHeight(for: dynamicTypeSize))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            BottomFolderDrawer(
                isExpanded: $detailsDrawerExpanded,
                title: "APP DETAILS",
                summary: communityDetailsSummary,
                systemImage: "puzzlepiece.extension.fill",
                accessibilityIdentifier: "community-apps-details-drawer-toggle",
                panelHeight: communityDetailsDrawerHeight,
                maxPanelHeight: 420
            ) {
                communityDetailsPanel
            }
        }
        .navigationTitle("Community apps")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { HistoryView(updater: updater) } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel("Community apps history")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showHelp = true } label: {
                        Label("Community apps help", systemImage: "questionmark.circle")
                    }
                    Button {
                        updater.resetBaseline()
                        Task { await updater.check(forceRemote: true) }   // forces the baseline choice → re-scan
                    } label: {
                        Label("Reset baseline / re-scan Flipper", systemImage: "arrow.clockwise.circle")
                    }
                    .disabled(busy)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("More Community apps actions")
            }
        }
        .task {
            if updater.shouldLoadCatalog { await updater.check() }
            else if !busy, hasFileChannel, updater.uncheckedCleanupCount > 0 {
                await updater.reviewPendingRoutes()
            }
        }
        .sheet(isPresented: $showReleasePicker) {
            NavigationStack { PluginReleasePickerView(updater: updater) }
        }
        .sheet(isPresented: $showHelp) { CommunityAppsHelpView() }
    }

    private var communityStatusCard: some View {
        SectionCard(
            title: "Community apps",
            systemImage: "shippingbox",
            accessory: AnyView(StatusPill(
                text: transfer.activeChannel.label,
                color: transfer.activeChannel == .usb ? Theme.info : .secondary,
                systemImage: transfer.activeChannel.systemImage
            ))
        ) {
            statusRow
            if updater.canVerifyOnDevice {
                CommunityVerifyButton(
                    updater: updater,
                    isAvailable: !busy && hasFileChannel,
                    action: startVerification
                )
            }
        }
    }

    private var communityOverviewCard: some View {
        SectionCard(
            title: "Community catalog",
            systemImage: "puzzlepiece.extension.fill",
            accessory: AnyView(StatusPill(
                text: updater.manualReleaseTag ?? "Auto",
                color: updater.manualReleaseTag == nil ? Color.secondary : Theme.warning,
                systemImage: updater.manualReleaseTag == nil ? "wand.and.stars" : "pin.fill"
            ))
        ) {
            communityOverviewRow(
                title: "Release",
                detail: updater.tag.isEmpty ? "Not checked" : updater.tag,
                systemImage: "tag"
            )
            communityOverviewRow(
                title: "Changes",
                detail: communityChangesSummary,
                systemImage: "checklist"
            )
            communityOverviewRow(
                title: "Last run",
                detail: communityLastRunSummary,
                systemImage: lastRunNeedsAttention
                    ? "exclamationmark.triangle.fill" : "checkmark.seal"
            )
            Text("Pull down to check again. Open the folder tab below for releases, app selection, and audit details.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func communityOverviewRow(
        title: String,
        detail: String,
        systemImage: String
    ) -> some View {
        AdaptivePair(spacing: 5) {
            Label {
                Text(title).font(.subheadline.weight(.medium))
            } icon: {
                Image(systemName: systemImage)
                    .font(.subheadline)
                    .foregroundStyle(lastRunNeedsAttention && title == "Last run" ? Theme.warning : Theme.accent)
                    .frame(width: 22)
            }
        } trailing: {
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var communityChangesSummary: String {
        if updater.phase == .needsBaseline { return "First sync required" }
        if !updater.updates.isEmpty {
            return "\(updater.updates.count) changed · \(updater.selectedCount) selected"
        }
        if busy { return "Checking…" }
        if updater.uncheckedCleanupCount > 0 { return "\(updater.uncheckedCleanupCount) paths not checked" }
        if updater.cleanupReviewCount > 0 {
            return "\(updater.cleanupReviewCount) path\(updater.cleanupReviewCount == 1 ? " needs" : "s need") review"
        }
        if updater.cleanupActionCount > 0 { return "\(updater.cleanupActionCount) verified cleanup" }
        return updater.tag.isEmpty ? "Not checked" : "Up to date"
    }

    private var communityLastRunSummary: String {
        if let result = updater.verifyResult, !result.ok { return "Review required" }
        if let cleanup = updater.lastCleanup, !cleanup.kept.isEmpty {
            return "\(cleanup.kept.count) kept for review"
        }
        if updater.verifyResult != nil { return "Device check complete" }
        if let cleanup = updater.lastCleanup {
            return "\(cleanup.removed.count) cleaned"
        }
        return "No device check yet"
    }

    @ViewBuilder
    private var communityActionBar: some View {
        if case .installing = updater.phase {
            compactCommunityAction(
                title: updater.stopRequested ? "Stopping…" : "Stop install",
                systemImage: "stop.circle.fill",
                tint: Theme.danger,
                role: .destructive,
                action: updater.requestStop
            )
            .disabled(updater.stopRequested)
        } else if !busy,
                  updater.selectedCount > 0 || updater.pendingCleanupCount > 0 {
            VStack(spacing: 7) {
                UpdateActionRow {
                    if updater.selectedCount > 0 {
                        compactCommunityAction(
                            title: "Install \(updater.selectedCount)",
                            systemImage: "square.and.arrow.down.on.square",
                            tint: Theme.accent,
                            action: { Task { await updater.install() } }
                        )
                        .disabled(!hasFileChannel || updater.validating)
                        .accessibilityIdentifier("community-install-action")
                    }
                    if updater.cleanupActionCount > 0, !showCleanupConfirmation {
                        compactCommunityAction(
                            title: "Clean Up \(updater.cleanupActionCount)",
                            systemImage: "trash",
                            tint: Theme.warning,
                            role: .destructive,
                            action: requestCleanup
                        )
                        .disabled(!hasFileChannel)
                        .accessibilityIdentifier("community-cleanup-action")
                    }
                    let checkCount = updater.uncheckedCleanupCount + updater.cleanupReviewCount
                    if checkCount > 0, !showCleanupConfirmation {
                        compactCommunityAction(
                            title: updater.uncheckedCleanupCount > 0
                                ? "Check paths \(checkCount)" : "Recheck \(checkCount)",
                            systemImage: "checkmark.shield",
                            tint: Theme.warning,
                            action: { Task { await updater.reviewPendingRoutes() } }
                        )
                        .disabled(!hasFileChannel)
                        .accessibilityIdentifier("community-cleanup-recheck")
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 2)

                if showCleanupConfirmation {
                    InlineActionConfirmationRow(
                        title: "\(cleanupConfirmedPaths.count) verified old route\(cleanupConfirmedPaths.count == 1 ? "" : "s")",
                        detail: "Custom, modified and protected files stay untouched",
                        systemImage: "trash.slash.fill",
                        iconColor: Theme.warning,
                        tint: Theme.warning,
                        confirmTitle: "Clean Up",
                        confirmRole: .destructive,
                        accessibilityIdentifier: "community-cleanup-confirmation",
                        cancelAccessibilityLabel: "Cancel Community apps cleanup",
                        confirmAccessibilityLabel: "Confirm Community apps cleanup",
                        onCancel: cancelCleanup,
                        onConfirm: confirmCleanup
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func requestCleanup() {
        cleanupConfirmedPaths = Set(updater.pendingRouteCleanup.filter {
            updater.cleanupAssessment(for: $0)?.isActionable == true
        }.map { PluginRouteReconciliation.pathIdentity($0.legacyPath) })
        guard !cleanupConfirmedPaths.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            showCleanupConfirmation = true
        }
    }

    private func cancelCleanup() {
        cleanupConfirmedPaths = []
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            showCleanupConfirmation = false
        }
    }

    private func confirmCleanup() {
        guard !cleanupConfirmedPaths.isEmpty else {
            showCleanupConfirmation = false
            return
        }
        let confirmed = cleanupConfirmedPaths
        cleanupConfirmedPaths = []
        showCleanupConfirmation = false
        Task { await updater.cleanUpPendingRoutes(confirmedPaths: confirmed) }
    }

    private func compactCommunityAction(
        title: String,
        systemImage: String,
        tint: Color,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            UpdateActionLabel(title: title, systemImage: systemImage, tint: tint, fillsWidth: true)
        }
        .buttonStyle(.plain)
    }

    private var communityDetailsSummary: String {
        if updater.cleanupReviewCount > 0 {
            return updater.updates.isEmpty ? "\(updater.cleanupReviewCount) review"
                : "\(updater.updates.count) updates · \(updater.cleanupReviewCount) review"
        }
        if updater.uncheckedCleanupCount > 0 { return "\(updater.uncheckedCleanupCount) to check" }
        if updater.cleanupActionCount > 0, updater.updates.isEmpty { return "\(updater.cleanupActionCount) cleanup" }
        if updater.phase == .needsBaseline { return "First sync" }
        if !updater.updates.isEmpty {
            return "\(updater.updates.count) update\(updater.updates.count == 1 ? "" : "s")"
        }
        return updater.tag.isEmpty ? "Not checked" : "Up to date"
    }

    private var communityDetailsDrawerHeight: CGFloat {
        let releaseSection: CGFloat = 82
        let baselineSection: CGFloat = updater.phase == .needsBaseline ? 100 : 0
        let categoryRows = CGFloat(min(max(installCategories.count, 1), 4)) * 40
        let updateSection: CGFloat = updater.updates.isEmpty ? 36 : 42 + categoryRows
        let lastRunSection: CGFloat = updater.verifyResult != nil || updater.lastCleanup != nil ? 110 : 0
        let reviewSection: CGFloat = updater.cleanupReviewCount > 0 ? 110 : 0
        return min(420, max(240, releaseSection + baselineSection + updateSection + lastRunSection + reviewSection))
    }

    private var communityDetailsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            AdaptivePair(spacing: 5) {
                Label("COMMUNITY RELEASE", systemImage: "tag")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.primary.opacity(0.62))
                    .tracking(0.8)
            } trailing: {
                StatusPill(
                    text: updater.manualReleaseTag ?? "Auto",
                    color: updater.manualReleaseTag == nil ? Color.secondary : Theme.warning,
                    systemImage: updater.manualReleaseTag == nil ? "wand.and.stars" : "pin.fill"
                )
            }

            AdaptivePair(spacing: 5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(updater.tag.isEmpty ? "No release loaded" : updater.tag)
                        .font(.caption2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(updater.manualReleaseTag == nil ? "Latest compatible release" : "Pinned release")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } trailing: {
                Button { showReleasePicker = true } label: {
                    UpdateActionLabel(title: "Choose", systemImage: "list.bullet", tint: Theme.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("community-release-picker-action")
            }

            if updater.phase == .needsBaseline {
                Divider().opacity(0.45)
                firstSyncDetails
            }

            if !updater.updates.isEmpty || !updater.blockedUpdates.isEmpty {
                Divider().opacity(0.45)
                changedAppsDetails
            }

            if updater.verifyResult != nil || updater.lastCleanup != nil {
                Divider().opacity(0.45)
                lastRunDetails
            }
            if updater.cleanupReviewCount > 0 {
                Divider().opacity(0.45)
                cleanupReviewDetails
            }
        }
    }

    private var firstSyncDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("FIRST SYNC", systemImage: "scope")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.primary.opacity(0.62))
                .tracking(0.8)
            UpdateActionRow(spacing: 8) {
                compactCommunityAction(
                    title: "Scan Flipper",
                    systemImage: "magnifyingglass",
                    tint: Theme.accent,
                    action: { Task { await updater.scanBaseline() } }
                )
                .disabled(!hasFileChannel)
                compactCommunityAction(
                    title: "Already installed",
                    systemImage: "checkmark.circle",
                    tint: .secondary,
                    action: updater.seedBaseline
                )
            }
        }
    }

    private var changedAppsDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            AdaptivePair(spacing: 5) {
                Label("CHANGED APPS", systemImage: "checklist")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.primary.opacity(0.62))
                    .tracking(0.8)
            } trailing: {
                selectMenu
            }
            if updater.changedFromScan > 0 {
                Label(
                    "\(updater.changedFromScan) local build\(updater.changedFromScan == 1 ? "" : "s") left unselected",
                    systemImage: "exclamationmark.shield.fill"
                )
                .font(.caption2)
                .foregroundStyle(Theme.warning)
            }
            LazyVStack(spacing: 6) {
                ForEach(installCategories, id: \.self) { category in
                    categorySection(category)
                }
                if !updater.blockedUpdates.isEmpty { incompatibleSection }
            }
        }
    }

    private var lastRunDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            AdaptivePair(spacing: 5) {
                Label(
                    "LAST RUN",
                    systemImage: lastRunNeedsAttention
                        ? "exclamationmark.triangle.fill" : "checkmark.seal"
                )
                .font(.caption2.weight(.bold))
                .foregroundStyle(lastRunNeedsAttention ? Theme.warning : Color.primary.opacity(0.62))
                .tracking(0.8)
            } trailing: {
                lastRunPills
            }
            if let result = updater.verifyResult {
                verifyDetail(result)
            }
            if let cleanup = updater.lastCleanup {
                if updater.verifyResult != nil { Divider().opacity(0.35) }
                cleanupDetail(cleanup)
            }
        }
    }

    private var cleanupReviewDetails: some View {
        let reviews = updater.cleanupReviewCandidates
        // Only link to an entry that is actually visible in Last Run. A changed
        // reason or a path outside its capped list still needs its own row.
        let remaining = reviews.filter { candidate in
            guard let history = updater.lastCleanup,
                  history.kept.prefix(Self.cleanupHistoryLimit).contains(candidate.legacyPath),
                  let reason = history.keptReasons[PluginRouteReconciliation.pathIdentity(candidate.legacyPath)]
            else { return true }
            return updater.cleanupAssessment(for: candidate)?.reviewReason != reason
        }
        let repeated = reviews.count - remaining.count
        let reference = repeated == 0 ? "" : " · \(repeated) shown in Last Run"
        return VStack(alignment: .leading, spacing: 8) {
            Label("\(reviews.count) path\(reviews.count == 1 ? " needs" : "s need") review\(reference)",
                  systemImage: "exclamationmark.triangle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.warning)
                .accessibilityIdentifier("community-cleanup-review-count")
            ForEach(remaining, id: \.legacyPath) { candidate in
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.legacyPath)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Theme.warning)
                    if let reason = updater.cleanupAssessment(for: candidate)?.reviewReason {
                        Text(reason.message).font(.caption2)
                            .foregroundStyle(Color.primary.opacity(0.72))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Bulk-selection menu used in the bottom app-details drawer.
    private var selectMenu: some View {
        Menu {
            Button("Select all") { select { _ in true } }
            Button("Deselect all") { select { _ in false } }
            Divider()
            Button("Only new") { select(\.isNew) }
            Button("Only updates") { select { !$0.isNew } }
            Divider()
            Button("Only base pack") { select { $0.pack == "base" } }
            Button("Only extra pack") { select { $0.pack == "extra" } }
        } label: {
            HStack(spacing: 4) {
                Text("\(updater.selectedCount)/\(updater.installableUpdates.count)")
                    .font(.caption2).foregroundStyle(.secondary)
                Image(systemName: "checklist").font(.caption2).foregroundStyle(Theme.accent)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Select Community apps")
        .accessibilityValue("\(updater.selectedCount) of \(updater.installableUpdates.count) selected")
    }

    private var hasFileChannel: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-community-apps-layout-qa")
            || ProcessInfo.processInfo.arguments.contains("-community-apps-verify-qa")
            || ProcessInfo.processInfo.arguments.contains("-community-route-cleanup-qa") {
            return true
        }
        #endif
        return transfer.activeChannel == .usb || ble.state == .ready || ble.state == .connected
    }

    private func refreshCommunityApps() async {
        guard !busy else { return }
        await updater.check(forceRemote: true)
        if hasFileChannel { await updater.validateCompatibility() }
    }

    private func startVerification() {
        Task { await updater.verifyInstalled() }
    }

    private var busy: Bool {
        if updater.validating { return true }
        switch updater.phase {
        case .fetching, .downloading, .scanning, .installing, .cleaning, .verifying, .reviewingRoutes:
            return true
        default: return false
        }
    }

    /// Whether the consolidated "Last run" card should open expanded — only when there's
    /// something that actually needs a look (a failed verify, or a duplicate kept for
    /// manual review), not just routine "everything's fine" output.
    private var lastRunNeedsAttention: Bool {
        if let vr = updater.verifyResult, !vr.ok { return true }
        if let cl = updater.lastCleanup, !cl.kept.isEmpty { return true }
        return false
    }

    private var lastRunPills: some View {
        HStack(spacing: 6) {
            if let vr = updater.verifyResult { verifyPills(vr) }
            if let cl = updater.lastCleanup { cleanupPills(cl) }
        }
    }

    private func verifyPills(_ vr: VerifyResult) -> some View {
        HStack(spacing: 6) {
            Text("\(vr.verified)✓").font(.caption).foregroundStyle(Theme.success)
            if !vr.ok { Text("\(vr.failed.count)✗").font(.caption).foregroundStyle(Theme.warning) }
        }
    }

    private func cleanupPills(_ cl: CleanupResult) -> some View {
        HStack(spacing: 6) {
            if !cl.removed.isEmpty { Text("\(cl.removed.count) removed").font(.caption).foregroundStyle(Theme.success) }
            if !cl.kept.isEmpty { Text("\(cl.kept.count) kept").font(.caption).foregroundStyle(Theme.warning) }
        }
    }

    @ViewBuilder private func cleanupDetail(_ cl: CleanupResult) -> some View {
        if !cl.removed.isEmpty {
            Text("Removed obsolete Community Pack route\(cl.removed.count == 1 ? "" : "s") (verified history):")
                .font(.caption2).foregroundStyle(Color.primary.opacity(0.72))
                .accessibilityIdentifier("community-cleanup-removed")
            Text(cl.removed.prefix(Self.cleanupHistoryLimit).joined(separator: "\n")
                 + (cl.removed.count > Self.cleanupHistoryLimit ? "\n…" : ""))
                .font(.system(.caption2, design: .monospaced)).foregroundStyle(Theme.success)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("community-cleanup-removed-paths")
        }
        if !cl.kept.isEmpty {
            Text("Kept for review — these paths were not removed:")
                .font(.caption2).foregroundStyle(Color.primary.opacity(0.72))
                .accessibilityIdentifier("community-cleanup-kept")
            ForEach(Array(cl.kept.prefix(Self.cleanupHistoryLimit)), id: \.self) { path in
                VStack(alignment: .leading, spacing: 3) {
                    Text(path).font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Theme.warning)
                    Text((cl.keptReasons[PluginRouteReconciliation.pathIdentity(path)]
                          ?? .verificationChanged).message)
                        .font(.caption2).foregroundStyle(Color.primary.opacity(0.72))
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("community-cleanup-kept-paths")
            }
        }
    }

    @ViewBuilder private func verifyDetail(_ vr: VerifyResult) -> some View {
        HStack(spacing: 8) {
            StatusPill(text: "\(vr.verified) verified", color: Theme.success, systemImage: "checkmark.circle.fill")
            if !vr.ok {
                StatusPill(text: "\(vr.failed.count) failed", color: Theme.warning, systemImage: "xmark.circle.fill")
            }
            Spacer()
            Text(vr.tag).font(.caption2).foregroundStyle(.secondary)
        }
        if !vr.ok {
            Text(vr.failed.prefix(8).joined(separator: "\n") + (vr.failed.count > 8 ? "\n…" : ""))
                .font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Listed below — tap Install to (re)install them.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    /// Distinct install-location categories (the `/ext/apps/<category>/` folder each
    /// app actually lands in), alphabetical, with the uncategorised bucket last.
    private var installCategories: [String] {
        Set(updater.installableUpdates.map(\.targetCategory)).sorted { a, b in
            if a.isEmpty != b.isEmpty { return !a.isEmpty }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }

    /// One install-category section: collapsed by default. The header has TWO tap
    /// targets — a checkbox that selects/deselects the whole category (skip e.g. Games
    /// in one tap), and the rest of the row which expands to reveal each app's own
    /// toggle. Kept as sibling buttons so the checkbox tap never triggers expand.
    @ViewBuilder private func categorySection(_ category: String) -> some View {
        let items = updater.installableUpdates.filter { $0.targetCategory == category }
        let sel = items.filter(\.selected).count
        let box = sel == 0 ? "square" : (sel == items.count ? "checkmark.square.fill" : "minus.square.fill")
        let isOpen = expandedCategories.contains(category)
        let categoryTitle = category.isEmpty ? "Other" : category
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Button { setSelected(sel < items.count, inCategory: category) } label: {
                    Image(systemName: box)
                        .font(.body)
                        .foregroundStyle(sel == 0 ? Color.primary.opacity(0.55) : Theme.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sel < items.count ? "Select category" : "Deselect category")
                .accessibilityValue("\(categoryTitle), \(sel) of \(items.count) selected")
                Button {
                    withAnimation(.snappy) { toggleExpanded(category) }
                } label: {
                    HStack(spacing: 6) {
                        Text(categoryTitle)
                            .font(.caption).fontWeight(.medium)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(sel)/\(items.count)")
                            .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                            .font(.caption2).fontWeight(.semibold).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            }
            if isOpen {
                ForEach(items) { u in
                    row(for: u)
                        .padding(.leading, 28)
                        .contextMenu {
                            Button { updater.addExclusion(u.name) } label: {
                                Label("Protect (never update)", systemImage: "lock")
                            }
                        }
                }
            }
            Divider().opacity(0.25)
        }
    }

    private func toggleExpanded(_ category: String) {
        if expandedCategories.contains(category) {
            expandedCategories.remove(category)
        } else {
            expandedCategories.insert(category)
        }
    }

    private func setSelected(_ selected: Bool, inCategory category: String) {
        updater.setSelected(selected) { $0.targetCategory == category }
    }

    private var incompatibleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { incompatibleExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(Theme.danger)
                    Text("Incompatible").font(.subheadline).fontWeight(.medium)
                    Text("\(updater.blockedUpdates.count)")
                        .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    Image(systemName: incompatibleExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption2).fontWeight(.semibold).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(incompatibleExpanded ? "Expanded" : "Collapsed")

            if incompatibleExpanded {
                ForEach(updater.blockedUpdates) { update in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption).foregroundStyle(Theme.danger).frame(width: 18)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(update.name).font(.subheadline)
                            Text(updater.reason(update) ?? FapCompatibility.unknownDeviceReason)
                                .font(.caption2).foregroundStyle(Theme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Text(update.pack == "base" ? "BASE" : "EXTRA")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 28)
                }
            }
            Divider().opacity(0.25)
        }
    }

    @ViewBuilder private var statusRow: some View {
        switch updater.phase {
        case .idle:
            if updater.updates.isEmpty {
                Label("Pull down to check for updates", systemImage: "arrow.down")
                    .foregroundStyle(.secondary)
            }
        case .needsBaseline: EmptyView()
        case .fetching:    progress("Checking GitHub…")
        case .downloading: progress("Downloading packs…")
        case .scanning(let i, let n): progress("Scanning via \(transfer.activeChannel.label)… \(i)/\(n)")
        case .verifying: EmptyView()
        case .installing(let i, let n): installingRow(i, n)
        case .cleaning(let i, let n): progress("Cleaning old routes… \(i)/\(n)")
        case .reviewingRoutes(let i, let n): progress("Checking old paths… \(i)/\(n)")
        case .done(let m):
            Label(m, systemImage: "checkmark.circle.fill").foregroundStyle(Theme.success)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let m):
            ActionableErrorView(
                title: "Community apps check failed",
                message: m,
                actionTitle: "Retry",
                action: { Task { await updater.check(forceRemote: true) } }
            )
        }
    }

    private func progress(_ text: String) -> some View {
        LoadingStateView(title: text, compact: true)
    }

    /// Live install row: app counter + the current file's name and a real byte
    /// progress bar, so it's obvious it's moving (not hung).
    @ViewBuilder private func installingRow(_ i: Int, _ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LoadingStateView(
                title: "Installing via \(updater.installDetail?.channel.label ?? transfer.activeChannel.label)",
                detail: "App \(i)/\(n)",
                compact: true
            )
            if let d = updater.installDetail {
                UnifiedProgressView(
                    title: d.name,
                    detail: d.attempt > 1
                        ? "retry \(d.attempt) · \(byteStr(d.sent)) / \(byteStr(d.total))"
                        : "\(byteStr(d.sent)) / \(byteStr(d.total))",
                    fraction: Double(d.sent) / Double(max(d.total, 1)),
                    tint: Theme.warning
                )
            }
        }
    }

    private func byteStr(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    /// Row for one update, keyed and looked up by `id` rather than a `ForEach($array)`
    /// positional Binding. `updater.updates` shrinks the moment an install/exclusion
    /// completes (`removeAll`/reassignment); a `ForEach($array)`-projected Binding can
    /// still be resolving a now-stale index at that exact moment (SwiftUI keeps the
    /// screen "warm" even one level back in the nav stack), which trapped with an
    /// out-of-bounds Array subscript inside SwiftUI's own Toggle/ForEach machinery. An
    /// id-based lookup Binding just no-ops if the item is already gone instead of
    /// crashing — this is by VALUE (a snapshot for this render), the Binding is the
    /// only thing that reaches back into the live array, and only by id, never by index.
    private func row(for u: PluginUpdate) -> some View {
        Toggle(isOn: selectionBinding(for: u.id)) {
            AdaptivePair(spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(u.name).font(.subheadline)
                    Text(updateSubtitle(u))
                        .font(.caption2)
                        .foregroundStyle(Color.primary.opacity(0.72))
                }
            } trailing: {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(u.needsRouteMigration ? "MOVE" : (u.isNew ? "NEW" : "UPD"))
                        .font(.caption2).bold()
                        .foregroundStyle(u.isNew ? Theme.success : Theme.warning)
                        .accessibilityIdentifier(u.needsRouteMigration ? "community-route-move" : "community-update-kind")
                    Text(byteStr(u.size))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(RowSwitchStyle())
        .frame(minHeight: 44)
    }

    private func selectionBinding(for id: PluginUpdate.ID) -> Binding<Bool> {
        Binding(
            get: { updater.updates.first { $0.id == id }?.selected ?? false },
            set: { updater.setSelected($0, id: id) }
        )
    }

    private func updateSubtitle(_ update: PluginUpdate) -> String {
        // The install category is now the section header, so the row shows the
        // orthogonal context: which pack it came from (and its original folder if
        // the installer re-routes it somewhere else).
        var s = update.pack == "base" ? "Base pack" : "Extra pack"
        if update.needsRouteMigration { return s + " · install at new path: " + update.targetPath }
        if update.isRouted { s += " · from \(update.category)" }
        return s
    }

    /// Set each row's selection to whether it matches the predicate.
    private func select(_ match: (PluginUpdate) -> Bool) {
        updater.selectOnly(where: match)
    }
}

/// Primary control for the explicit Community Apps device verification. Keeping the
/// progress and result inside one button makes its availability and current outcome
/// legible without duplicating a second progress surface above it.
private struct CommunityVerifyButton: View {
    @ObservedObject var updater: PluginUpdater
    let isAvailable: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var progress: PluginVerificationProgress? {
        updater.verificationProgress
    }

    private var tint: Color {
        if progress != nil { return Theme.accent }
        if !isAvailable { return .secondary }
        if let result = updater.verifyResult {
            return result.ok ? Theme.success : Theme.warning
        }
        return Theme.accent
    }

    private var title: String {
        if progress != nil { return "Verifying on device" }
        if let result = updater.verifyResult {
            return result.ok ? "Verified on device" : "Verification needs review"
        }
        return "Verify on device"
    }

    private var count: String? {
        if let progress { return "\(progress.current)/\(progress.total)" }
        if updater.verifyResult != nil {
            return "\(updater.verifyResult?.verified ?? 0)/\(updater.verificationTotalCount)"
        }
        return nil
    }

    private var systemImage: String {
        if progress != nil { return "arrow.triangle.2.circlepath" }
        if let result = updater.verifyResult {
            return result.ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
        }
        return "checkmark.shield"
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                AdaptivePair(spacing: 4) {
                    Label {
                        Text(title).foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: systemImage).foregroundStyle(tint)
                    }
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                } trailing: {
                    if let count {
                        Text(count)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }

                if let progress {
                    ProgressView(value: progress.fraction)
                        .tint(tint)
                        .accessibilityIdentifier("community-verify-progress")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .background(
                tint.opacity(colorScheme == .light ? 0.18 : 0.14),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        tint.opacity(colorScheme == .light ? 0.26 : 0.14),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityIdentifier("community-verify-on-device")
        .accessibilityLabel(title)
        .accessibilityValue(count.map { "\($0) apps" } ?? "Ready")
    }
}

private struct CommunityAppsHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Label("Community apps checks All The Plugins and shows only changed files.",
                      systemImage: "puzzlepiece.extension")
                Label("The first sync creates a baseline from the current Flipper or selected release.",
                      systemImage: "scope")
                Label("Apps with the wrong firmware API are blocked before installation.",
                      systemImage: "exclamationmark.shield")
                Label("Protected Tumoflip apps are never replaced automatically.",
                      systemImage: "lock.shield")
                Label("Clean Up is a separate transaction and removes only old pack bytes after both paths are verified.",
                      systemImage: "trash")
                Label("A stopped transfer discards only the incomplete app file.",
                      systemImage: "stop.circle")
            }
            .navigationTitle("Community apps help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Manual pins are deliberate rollback choices; Auto follows the newest complete pack.
struct PluginReleasePickerView: View {
    @ObservedObject var updater: PluginUpdater
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PluginReleaseChoices(
            releases: updater.availableReleases,
            selection: updater.manualReleaseTag,
            loading: updater.loadingReleases
        ) { tag in
            updater.setManualReleaseTag(tag)
            dismiss()
        }
        .navigationTitle("Release")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
        }
        .refreshable { await updater.loadAvailableReleases(forceRemote: true) }
        .task { await updater.loadAvailableReleases(forceRemote: true) }
    }
}

private struct PluginReleaseChoices: View {
    let releases: [PluginReleaseInfo]
    let selection: String?
    let loading: Bool
    let onPick: (String?) -> Void

    var body: some View {
        List {
            Section {
                Button {
                    onPick(nil)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Auto").foregroundStyle(.primary)
                            Text("Newest complete published pack")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if selection == nil {
                            Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        }
                    }
                    .rowActionLabel()
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("community-release-auto")
            }

            Section {
                if loading && releases.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if releases.isEmpty {
                    Text("Couldn't load releases from GitHub.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(releases) { release in
                    Button {
                        onPick(release.tag)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(release.tag).foregroundStyle(release.hasPacks ? .primary : .secondary)
                                Text(release.publishedAt, style: .date)
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !release.hasPacks {
                                Text("no packs").font(.caption2).foregroundStyle(Theme.warning)
                            } else if selection == release.tag {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                        .rowActionLabel()
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .disabled(!release.hasPacks)
                    .accessibilityIdentifier("community-release-\(release.tag)")
                }
            } header: {
                Text("Recent releases")
            } footer: {
                Text("Auto checks the newest complete pack, including same-day follow-ups. Selecting a release here pins it until you choose Auto again.")
            }
        }
    }
}

#if DEBUG
struct CommunityReleaseTapQAView: View {
    @State private var selected: String?
    private let releases = ["fixture-1", "fixture-2", "unavailable"].map {
        PluginReleaseInfo(tag: $0, publishedAt: Date(timeIntervalSince1970: 1_700_000_000), hasPacks: $0 != "unavailable")
    }

    var body: some View {
        VStack {
            Text(selected ?? "Auto").accessibilityIdentifier("community-release-result")
            PluginReleaseChoices(releases: releases, selection: selected, loading: false) { selected = $0 }
        }
    }
}
#endif
