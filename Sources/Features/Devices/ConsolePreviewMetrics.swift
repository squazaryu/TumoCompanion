import SwiftUI

enum ConsolePreviewMetrics {
    static let minimumHeight: CGFloat = 108

    static func height(matchingControls measured: CGFloat) -> CGFloat {
        guard measured.isFinite else { return minimumHeight }
        return max(minimumHeight, measured.rounded(.up))
    }
}

/// Measure inside the tab/navigation safe area, never against the physical
/// display. In landscape the metadata row moves above Updates on the right.
struct DashboardLayout {
    let wide: Bool
    let narrowSources: Bool
    let iconTools: Bool
    let toolColumns: Int
    let inset: CGFloat
    let sideInset: CGFloat
    let gap: CGFloat
    let titleHeight: CGFloat
    let previewHeight: CGFloat
    let metadataHeight: CGFloat
    let sectionHeight: CGFloat
    let sourceHeight: CGFloat
    let toolHeight: CGFloat
    private let toolRows: CGFloat

    var consoleHeight: CGFloat { titleHeight + previewHeight + (wide ? 0 : metadataHeight) }
    var sourcesHeight: CGFloat { sectionHeight + 2 * sourceHeight }
    var quickHeight: CGFloat { sectionHeight + toolRows * toolHeight }
    var requiredHeight: CGFloat {
        if wide {
            return max(consoleHeight + quickHeight, metadataHeight + sourcesHeight) + 2 * inset
        }
        return consoleHeight + quickHeight + sourcesHeight + 2 * inset + 2 * gap
    }

    init(size: CGSize, type: DynamicTypeSize, toolCount: Int = 6) {
        let count = min(6, max(1, toolCount))
        wide = size.width >= 560 && size.height < 560
        narrowSources = size.width < (wide ? 712 : 360)
        sideInset = size.width < 365 ? 10 : (wide ? 12 : 18)
        let compact = size.height < (wide ? 300 : 540)
        inset = compact ? 2 : 6
        gap = wide ? 14 : (compact ? 2 : 9)

        // Three 44 pt control rows are non-negotiable: connection, Quick
        // Access and Updates. Respect the floating tab bar at larger settings.
        let clearance: CGFloat = type.isAccessibilitySize ? 16 : 6
        let available = max(0, size.height - 2 * inset - clearance)
        let columns = count == 4 ? 2 : min(count, 3)
        let rows = CGFloat((count + columns - 1) / columns)
        let mirrorMin = ConsolePreviewMetrics.minimumHeight
        if wide {
            let extra = max(0, available - (44 + mirrorMin + 44 + 44))
            iconTools = available < 44 + mirrorMin + 44 + rows * 56
            toolRows = iconTools ? 1 : rows
            titleHeight = 44
            sectionHeight = 44
            let toolMin: CGFloat = iconTools ? 44 : 56
            let spare = max(0, available - 88 - mirrorMin - toolRows * toolMin)
            previewHeight = mirrorMin + min(40, floor(spare * 0.52))
            toolHeight = toolMin + min(44, floor((spare - previewHeight + mirrorMin) / toolRows))
            metadataHeight = 44 + min(12, floor(extra * 0.14))
            sourceHeight = min(92, max(44, floor((available - metadataHeight - sectionHeight) / 2)))
        } else {
            let fixed = 44 + mirrorMin + 32 + 44 + 44 + 2 * 44 + 2 * gap
            iconTools = available < fixed + 54 * rows
            toolRows = iconTools ? 1 : rows
            let extra = max(0, available - fixed - toolRows * 44)
            titleHeight = 44 + min(18, floor(extra * 0.075))
            metadataHeight = 32 + min(24, floor(extra * 0.09))
            previewHeight = mirrorMin + min(42, floor(extra * 0.14))
            sectionHeight = 44 + min(22, floor(extra * 0.09))
            let budget = available - titleHeight - previewHeight - metadataHeight - 2 * sectionHeight - 2 * gap
            let spare = max(0, budget - 88 - 44 * toolRows)
            sourceHeight = 44 + min(36, floor(spare * 0.145))
            toolHeight = max(44, min(112, floor((budget - 2 * sourceHeight) / toolRows)))
        }
        toolColumns = iconTools ? count : columns
    }
}
