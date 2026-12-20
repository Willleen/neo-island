// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (handleScroll,
// followSwipe, performThresholdHaptic; page turns left out) — GPL-3.0, see
// LICENSE.

import AppKit

extension IslandPanelController {
    /// Two-finger trackpad swipes that start on the notch strip (or, while
    /// opened, anywhere on the island).
    func handleScroll(_ sample: NotchScrollSample, at screenLocation: NSPoint) {
        guard state.preferences.swipeGesturesEnabled else {
            if swipeTracker.total != .zero {
                swipeTracker.reset()
                if state.isPulling, pressStart == nil { state.endPull() }
            }
            return
        }
        let isOpened = state.notchStatus == .opened
        if sample.phase == .began {
            let onNotch = isPointInClosedSurfaceArea(screenLocation)
                || (isOpened && isPointInOpenedPullArea(screenLocation))
            let onOpenedIsland = isOpened && isPointInExpandedArea(screenLocation)
            guard onNotch || onOpenedIsland else {
                swipeTracker.reset()
                return
            }
            swipeStartedOnNotch = onNotch
        }
        let wasTracking = swipeTracker.total != .zero || sample.phase == .began
        let direction = swipeTracker.handle(sample)

        // The island follows the fingers vertically, like a rubber band.
        if wasTracking, pressStart == nil {
            followSwipe(isOpened: isOpened, ended: sample.phase == .ended)
        }

        guard let direction else { return }
        if !swipeStartedOnNotch && isOpened && direction == .down { return }
        guard state.swipeHasEffect(direction) else { return }
        cancelHoverOpenImmediately()
        let commitsOpenOrClose = (isOpened && direction == .up) || (!isOpened && direction == .down)
        if commitsOpenOrClose {
            performThresholdHaptic()
        } else {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        state.endPull()
        state.handleNotchSwipe(direction)
    }

    /// Mirrors the vertical finger travel of a two-finger swipe onto the
    /// island: down stretches the closed island, up pushes the opened one
    /// back toward the notch. Released on gesture end or once it fires.
    private func followSwipe(isOpened: Bool, ended: Bool) {
        let total = swipeTracker.total
        guard !ended, !swipeTracker.hasFiredInGesture, total != .zero,
              abs(total.height) >= abs(total.width) else {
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
        state.setPull(pull)
    }

    /// One trackpad click when a pull passes the open / close point.
    /// Only Force Touch trackpads with a finger on them can play it.
    func performThresholdHaptic() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
}
