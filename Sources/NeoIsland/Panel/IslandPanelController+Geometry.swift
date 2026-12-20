// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (closedSurfaceRect,
// rectContainsIncludingEdges, closedPanelWidth, panel size and
// openedPanelWidth) — GPL-3.0, see LICENSE.

import AppKit

/// Pure geometry helpers, kept static so they can be unit-tested without a
/// real screen or window.
extension IslandPanelController {
    /// The closed pill's rect: `closedWidth` wide, centered on the notch.
    nonisolated static func closedSurfaceRect(
        notchRect: NSRect,
        closedWidth: CGFloat
    ) -> NSRect {
        let cx = notchRect.midX
        return NSRect(
            x: cx - closedWidth / 2,
            y: notchRect.minY,
            width: closedWidth,
            height: notchRect.height
        )
    }

    nonisolated static func rectContainsIncludingEdges(_ rect: NSRect, point: NSPoint) -> Bool {
        point.x >= rect.minX
            && point.x <= rect.maxX
            && point.y >= rect.minY
            && point.y <= rect.maxY
    }

    /// Hit width of the closed island. Notched displays wrap the physical
    /// notch with a wing on each side (wider while an activity owns them);
    /// external displays use a generous fixed hit area because the pill
    /// there is content-sized in SwiftUI. Popping adds a little hover budget.
    nonisolated static func closedPanelWidth(
        notchWidth: CGFloat,
        isNotchedDisplay: Bool,
        notchStatus: NotchStatus,
        wingWidth: CGFloat = 44
    ) -> CGFloat {
        let popBonus: CGFloat = notchStatus == .popping ? 18 : 0
        if isNotchedDisplay {
            return notchWidth + 2 * wingWidth + popBonus
        }
        return 360 + popBonus
    }

    nonisolated static let preferredNotchOpenedPanelWidth: CGFloat = 540
    nonisolated static let preferredTopBarOpenedPanelWidth: CGFloat = 520

    /// Always the maximum (opened) panel size so the window never needs to
    /// resize: wide enough for the widest page, tall enough for the
    /// tallest. Each page draws a smaller island inside it.
    nonisolated static func panelSize(
        notchSize: CGSize,
        closedHeight: CGFloat,
        visibleWidth: CGFloat,
        hasNotch: Bool
    ) -> CGSize {
        let panelWidth = min(
            IslandPageLayout.pagesWidth(notchWidth: notchSize.width),
            openedPanelWidth(visibleWidth: visibleWidth, hasNotch: hasNotch)
        )
        let header = max(notchSize.height, closedHeight)
        let content = IslandPageLayout.maxContentHeight(headerHeight: closedHeight)
        return CGSize(
            width: panelWidth + IslandChromeMetrics.openedShadowHorizontalInset * 2,
            height: header + content + IslandChromeMetrics.openedShadowBottomInset
        )
    }

    nonisolated static func openedPanelWidth(visibleWidth: CGFloat, hasNotch: Bool) -> CGFloat {
        let preferredWidth = hasNotch
            ? preferredNotchOpenedPanelWidth
            : preferredTopBarOpenedPanelWidth
        return max(360, min(preferredWidth, visibleWidth - 32))
    }
}
