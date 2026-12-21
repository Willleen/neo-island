// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandPanelView.swift (press / pull / tuck
// helpers) — GPL-3.0, see LICENSE.

import SwiftUI

/// Press, rubber-band pull and hidden-island math of `IslandView`.
extension IslandView {
    // MARK: - Press and rubber-band pull

    /// Live pull applied to the island's height, kept inside the window.
    var pullHeight: CGFloat {
        let pull = state.pullOffset
        guard !isTuckedIntoNotch || isPeekingFromSwipe else { return 0 }
        if usesOpenedVisualState {
            return min(pull, IslandChromeMetrics.openedShadowBottomInset - 2)
        }
        return max(0, pull)
    }

    var swipeBottomShift: CGFloat {
        guard let slope = state.downwardSwipeSlope else { return 0 }
        // Soften only the lateral response, including at full extension.
        return max(-18, min(18, pullHeight * slope)) * 0.75
    }

    var pullOffsetX: CGFloat {
        let limit: CGFloat = usesOpenedVisualState ? IslandChromeMetrics.openedShadowHorizontalInset - 4 : 26
        return max(-limit, min(limit, state.pullOffsetX))
    }

    var pullNarrowing: CGFloat {
        1 - max(0, pullHeight) / 650
    }

    /// Opened content dims as the island is pushed back toward the notch.
    var openedContentPullOpacity: Double {
        let pull = min(0, state.pullOffset)
        return Double(max(0.25, 1 + pull / 90))
    }

    /// 1 while opened; the closed pill's size relative to the opened
    /// island while closed.
    func openedContentShapeScale(openedWidth: CGFloat, openedHeight: CGFloat, closedWidth: CGFloat) -> CGSize {
        guard !usesOpenedVisualState, openedWidth > 0, openedHeight > 0 else {
            return CGSize(width: 1, height: 1)
        }
        return CGSize(
            width: max(0.05, min(1, closedWidth / openedWidth)),
            height: max(0.05, min(1, closedNotchHeight / openedHeight))
        )
    }

    /// Finger on: track it. Let go and still open: wobble back. Let go
    /// because the pull closed the island: ride the close spring.
    var pullAnimation: Animation {
        if state.isPulling { return IslandMotion.pullTracking }
        return usesOpenedVisualState ? IslandMotion.pullRelease : IslandMotion.close
    }

    var pressScale: CGFloat {
        guard state.isPressed, !usesOpenedVisualState, !isTuckedIntoNotch else { return 1 }
        return 1.035
    }

    /// Pointer is over the closed island's hit area, from the global mouse
    /// monitor (works while another app is active).
    var isClosedHovered: Bool {
        !usesOpenedVisualState && state.isPointerOverNotch
    }

    // MARK: - Hidden island

    /// The closed island is pulled into the notch (swiped away).
    var isTuckedIntoNotch: Bool {
        !usesOpenedVisualState && state.isIslandTuckedAway
    }

    private var isPeekingFromSwipe: Bool {
        state.downwardSwipeSlope != nil && !state.fullscreenHiding.hidesIsland
    }

    /// Hovering the tucked island peeks it out a little, with a glow.
    var isPeekingFromNotch: Bool {
        isTuckedIntoNotch && (isClosedHovered || isPeekingFromSwipe) && !state.fullscreenHiding.hidesIsland
    }

    var tuckedOpacity: Double {
        IslandMotion.tuckedOpacity(isTucked: isTuckedIntoNotch, isPeeking: isPeekingFromNotch)
    }

    var tuckedScaleY: CGFloat {
        IslandMotion.tuckedScaleY(isTucked: isTuckedIntoNotch, isPeeking: isPeekingFromNotch, isExternal: !screen.hasNotch)
    }

    func tuckedScaleX(for pill: V6ClosedPill) -> CGFloat {
        IslandMotion.tuckedScaleX(
            isTucked: isTuckedIntoNotch,
            isPeeking: isPeekingFromNotch,
            isExternal: !screen.hasNotch,
            pillWidth: pill.resolvedWidth,
            physicalNotchWidth: pill.physicalNotchWidth
        )
    }
}
