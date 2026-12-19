import SwiftUI

enum ConsolePreviewMetrics {
    static let minimumHeight: CGFloat = 108

    static func height(matchingControls measured: CGFloat) -> CGFloat {
        guard measured.isFinite else { return minimumHeight }
        return max(minimumHeight, measured.rounded(.up))
    }
}

/// The input is the *safe* content rect after navigation and tab bars, not
/// UIScreen bounds. Budget space for controls first, then spend spare height
/// on subtitles, labels and spacing. Nothing on the dashboard scrolls.
struct DashboardLayout {
    let wide: Bool
    let gridSources: Bool
    let narrowSources: Bool
    let iconTools: Bool
    let compact: Bool
    let inset: CGFloat
    let gap: CGFloat
    let sourceHeight: CGFloat
    let toolHeight: CGFloat
    let toolColumns: Int
    private let toolRows: CGFloat
    private let toolChrome: CGFloat

    var consoleHeight: CGFloat { compact ? 168 : 200 }
    var sourcesHeight: CGFloat { 52 + (gridSources ? 2 : 4) * sourceHeight }
    var quickHeight: CGFloat { toolHeight * toolRows + toolChrome }
    var requiredHeight: CGFloat {
        if wide { return max(consoleHeight + quickHeight, sourcesHeight + 44) + gap + inset * 2 }
        return consoleHeight + sourcesHeight + quickHeight + 44 + gap * 3 + inset * 2
    }

    init(size: CGSize, type: DynamicTypeSize, toolCount: Int = 6) {
        wide = size.width >= 560 && size.height < 560
        // Large navigation titles and the floating tab bar can extend into the
        // proposed content rect at accessibility sizes. Reserve breathing room
        // without shrinking the 44 pt hit targets or the mirrored screen.
        let minimum: CGFloat = wide ? 238 : 434
        let clearance: CGFloat = type.isAccessibilitySize ? 24 : 4
        let height = max(minimum, size.height - clearance)
        let tight = height < (wide ? 356 : 630)
        gap = tight ? 6 : 10
        inset = tight ? 4 : 8
        let room = height - 2 * inset - (wide ? gap : 3 * gap)
        let count = min(6, max(1, toolCount))
        let labeledColumns = count == 4 ? 2 : min(3, count)
        let labeledRows = CGFloat((count + labeledColumns - 1) / labeledColumns)
        let labeledHeight = 36 + labeledRows * 44 + (labeledRows - 1) * 6
        let compactSourcesAndTools: CGFloat = 52 + 2 * 44 + 44
        let fullSourcesAndTools: CGFloat = 52 + 4 * 44 + 44
        let available = wide ? room : room - compactSourcesAndTools
        iconTools = available < 168 + labeledHeight
        toolColumns = iconTools ? count : labeledColumns
        toolRows = iconTools ? 1 : labeledRows
        toolChrome = iconTools ? 12 : 36 + (toolRows - 1) * 6
        let tools = toolRows * 44 + toolChrome
        compact = available < 200 + tools
        let console: CGFloat = compact ? 168 : 200
        gridSources = room < fullSourcesAndTools + (wide ? 0 : console + tools)
        narrowSources = gridSources && size.width < (wide ? 680 : 356)
        let rows: CGFloat = gridSources ? 2 : 4
        if wide {
            sourceHeight = max(44, min(66, floor((room - 96) / rows)))
            toolHeight = max(44, min(62, floor((room - console - toolChrome) / toolRows)))
        } else {
            let extra = max(0, room - console - 52 - rows * 44 - 44 - tools)
            sourceHeight = 44 + min(12, floor(extra / (rows + toolRows)))
            let toolRoom = extra - rows * (sourceHeight - 44)
            toolHeight = 44 + min(type.isAccessibilitySize ? 32 : 20, floor(toolRoom / toolRows))
        }
    }
}
