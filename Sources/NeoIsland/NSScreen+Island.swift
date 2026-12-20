// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (NSScreen notch helpers,
// resolveTargetScreen and computeIslandClosedHeight) — GPL-3.0, see LICENSE.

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
        Self.computeNotchSize(
            screenWidth: frame.width,
            safeAreaInsetsTop: safeAreaInsets.top,
            auxiliaryLeftWidth: auxiliaryTopLeftArea?.width ?? 0,
            auxiliaryRightWidth: auxiliaryTopRightArea?.width ?? 0
        )
    }

    /// Pure helper behind `notchSize` so it can be unit-tested without real
    /// screen hardware: the notch is whatever the menu bar areas left and
    /// right of it don't cover.
    static func computeNotchSize(
        screenWidth: CGFloat,
        safeAreaInsetsTop: CGFloat,
        auxiliaryLeftWidth: CGFloat,
        auxiliaryRightWidth: CGFloat
    ) -> CGSize {
        guard safeAreaInsetsTop > 0 else {
            return CGSize(
                width: externalDisplayNotchWidth,
                height: externalDisplayNotchHeight
            )
        }
        let notchWidth = screenWidth - auxiliaryLeftWidth - auxiliaryRightWidth + 4
        return CGSize(width: notchWidth, height: safeAreaInsetsTop)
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
        NSScreen.computeIslandClosedHeight(
            safeAreaInsetsTop: safeAreaInsets.top,
            topStatusBarHeight: topStatusBarHeight
        )
    }

    /// Pure helper so the height selection logic can be unit-tested without
    /// real screen hardware.
    static func computeIslandClosedHeight(
        safeAreaInsetsTop: CGFloat,
        topStatusBarHeight: CGFloat
    ) -> CGFloat {
        if safeAreaInsetsTop > 0 {
            return safeAreaInsetsTop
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
