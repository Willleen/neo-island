// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (handleScroll,
// followSwipe; interactive paging added) — GPL-3.0, see
// LICENSE.

import AppKit

extension IslandPanelController {
    /// Two-finger trackpad swipes that start on the notch strip (or, while
    /// opened, anywhere on the island).
    func handleScroll(_ sample: NotchScrollSample, at screenLocation: NSPoint) {
        guard pressStart == nil, !state.isFileDragActive, state.preferences.swipeGesturesEnabled else {
            if swipeTracker.isTracking, pressStart == nil { state.endPull() }
            swipeTracker.reset()
            return
        }
        let isOpened = state.notchStatus == .opened
        if sample.phase == .began {
            if swipeTracker.isTracking { state.endPull() }
            swipeTracker.reset()
            guard isPointInClosedSurfaceArea(screenLocation)
                    || (isOpened && isPointInExpandedArea(screenLocation)) else { return }
        } else if !swipeTracker.isTracking {
            return
        }
        let direction = swipeTracker.handle(sample, paging: isOpened)
        if swipeTracker.total != .zero {
            state.takeOverBootAnimation()
            cancelHoverOpenImmediately()
        }
        if isOpened, swipeTracker.axis == .horizontal {
            let width = IslandPageLayout.openedWidth(for: state.page, notchWidth: state.screenLayout.notchWidth)
            let available = panel.map { $0.frame.width - 2 * IslandChromeMetrics.openedShadowHorizontalInset }
            state.previewPageTurn(travel: swipeTracker.total.width, width: min(width, available ?? width))
        } else {
            state.pagePreview = nil
            followSwipe(isOpened: isOpened)
        }

        guard let direction, state.swipeHasEffect(direction) else { return }
        cancelHoverOpenImmediately()
        state.handleNotchSwipe(direction)
    }

    /// Mirrors the vertical finger travel of a two-finger swipe onto the
    /// island: down stretches the closed island, up pushes the opened one
    /// back toward the notch. Released on gesture end or once it fires.
    private func followSwipe(isOpened: Bool) {
        let total = swipeTracker.total
        guard swipeTracker.axis == .vertical else {
            if state.isPulling { state.endPull() }
            return
        }
        let dy = total.height
        let pull: CGFloat
        if isOpened {
            pull = dy < 0 ? max(-IslandRubberBand.maxCollapsePull, dy * 0.7) : 0
        } else {
            pull = dy > 0 ? IslandRubberBand.offset(dy, dimension: 60) : 0
        }
        if pull != 0 {
            // Use cumulative travel so a curved swipe can reverse smoothly.
            let slope = isOpened ? nil : IslandRubberBand.swipeSlope(for: total)
            state.setPull(pull, swipeSlope: slope)
        } else if state.isPulling {
            state.endPull()
        }
    }
}
