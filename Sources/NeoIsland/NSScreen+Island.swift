// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (NSScreen notch helpers
// and resolveTargetScreen) — GPL-3.0, see LICENSE.

import AppKit

// MARK: - NSScreen notch size helper

extension NSScreen {
    /// Simulated notch width used on non-notch (external) displays.
    /// Sized close to a real MacBook notch (~200pt) so the closed island
    /// doesn't feel disproportionately wide when the black rectangle is
    /// fully visible (not hidden behind a physical notch).
    static let externalDisplayNotchWidth: CGFloat = 190
    static let externalDisplayNotchHeight: CGFloat = 38

    var notchSize: CGSize {
        guard safeAreaInsets.top > 0 else {
            return CGSize(
                width: Self.externalDisplayNotchWidth,
                height: Self.externalDisplayNotchHeight
            )
        }

        let notchHeight = safeAreaInsets.top
        let leftPadding = auxiliaryTopLeftArea?.width ?? 0
        let rightPadding = auxiliaryTopRightArea?.width ?? 0
        let notchWidth = frame.width - leftPadding - rightPadding + 4

        return CGSize(width: notchWidth, height: notchHeight)
    }

    var hasNotch: Bool {
        safeAreaInsets.top > 0
    }

    var islandLayout: IslandScreenLayout {
        IslandScreenLayout(notchWidth: notchSize.width, closedHeight: islandClosedHeight, hasNotch: hasNotch)
    }

    var topStatusBarHeight: CGFloat {
        let reservedTopInset = max(0, frame.maxY - visibleFrame.maxY)
        if reservedTopInset > 0 {
            return reservedTopInset
        }

        if safeAreaInsets.top > 0 {
            return safeAreaInsets.top
        }

        return 24
    }

    /// On notch screens the island matches the physical notch height exactly
    /// so it sits flush with the notch bottom edge; elsewhere it matches the
    /// menu bar.
    var islandClosedHeight: CGFloat {
        if safeAreaInsets.top > 0 {
            return safeAreaInsets.top
        }
        return topStatusBarHeight
    }

    /// Picks the screen to anchor the island to: first notched screen →
    /// `NSScreen.main` → first available screen. `nil` only when no
    /// displays are connected.
    @MainActor
    static func islandTargetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        if let notchScreen = screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notchScreen
        }

        return NSScreen.main ?? screens[0]
    }
}

// MARK: - Opened island layout

/// Sizes of the opened island. neo-island has a single page, laid out like
/// open-island's widest (sessions) page.
enum IslandPageLayout {
    /// The opened notch shape draws its body inside concave top shoulders
    /// this wide, so content insets start from there.
    /// Matches `NotchShape.openedTopRadius`.
    static let shoulderInset: CGFloat = 22
    /// Visible width of the island's body (the frame adds the shoulders).
    static let bodyWidth: CGFloat = 480
    /// Content height below the notch-height header.
    static let contentHeight: CGFloat = 200
    /// Room kept on each side of the notch for the lanes beside it.
    static let laneWidth: CGFloat = 88
    static let sideInset: CGFloat = shoulderInset + 14

    /// Frame width of the opened island: the body plus the shoulders,
    /// widened when the notch needs it so the lanes beside it keep
    /// `laneWidth`.
    static func openedWidth(notchWidth: CGFloat) -> CGFloat {
        max(bodyWidth, notchWidth + 2 * laneWidth) + 2 * shoulderInset
    }
}
