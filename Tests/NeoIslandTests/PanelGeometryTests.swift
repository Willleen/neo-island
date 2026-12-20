// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/OverlayPanelControllerTests.swift (geometry and
// islandClosedHeight parts) and NowPlayingAndLockScreenTests.swift
// (pageHeightFollowsContent, pagedIslandKeepsLanesBesideTheNotch) —
// GPL-3.0, see LICENSE. The display-preference and panel-activation tests
// are left out: neo-island always picks the notched screen and has no
// OverlayDisplayPreferencePolicy / shouldActivatePanel.

import AppKit
import Testing
@testable import NeoIsland

struct PanelGeometryTests {
    @Test
    func closedSurfaceRectCentersOnNotch() {
        let notchRect = NSRect(x: 200, y: 900, width: 200, height: 38)
        let rect = IslandPanelController.closedSurfaceRect(notchRect: notchRect, closedWidth: 320)
        // Centered on notch midX (300), width 320
        #expect(rect.minX == 140)
        #expect(rect.minY == 900)
        #expect(rect.width == 320)
        #expect(rect.height == 38)
    }

    @Test
    func closedSurfaceRectHitTestingBoundary() {
        let notchRect = NSRect(x: 400, y: 1_000, width: 200, height: 38)
        let rect = IslandPanelController.closedSurfaceRect(notchRect: notchRect, closedWidth: 420)
        let contains = IslandPanelController.rectContainsIncludingEdges
        #expect(contains(rect, NSPoint(x: rect.minX + 2, y: rect.midY)))
        #expect(contains(rect, NSPoint(x: rect.maxX - 2, y: rect.midY)))
        #expect(!contains(rect, NSPoint(x: rect.minX - 1, y: rect.midY)))
        #expect(!contains(rect, NSPoint(x: rect.maxX + 1, y: rect.midY)))
    }

    @Test
    func edgeInclusiveHitTestingTreatsMaxBoundaryAsInside() {
        let rect = NSRect(x: 100, y: 200, width: 224, height: 8)
        let contains = IslandPanelController.rectContainsIncludingEdges
        #expect(contains(rect, NSPoint(x: 150, y: 208)))
        #expect(contains(rect, NSPoint(x: 324, y: 205)))
        #expect(!contains(rect, NSPoint(x: 325, y: 205)))
        #expect(!contains(rect, NSPoint(x: 150, y: 209)))
    }

    @Test
    func notchedDisplayClosedWidthWrapsPhysicalNotchWithWings() {
        // MacBook layout: outer width = 44 + physical notch + 44.
        let width = IslandPanelController.closedPanelWidth(
            notchWidth: 224, isNotchedDisplay: true, notchStatus: .closed
        )
        #expect(width == CGFloat(224 + 88))
        let wide = IslandPanelController.closedPanelWidth(
            notchWidth: 224, isNotchedDisplay: true, notchStatus: .closed, wingWidth: 60
        )
        #expect(wide == CGFloat(224 + 120))
    }

    @Test
    func externalDisplayClosedWidthUsesFixedHitArea() {
        let width = IslandPanelController.closedPanelWidth(
            notchWidth: 0, isNotchedDisplay: false, notchStatus: .closed
        )
        #expect(width == CGFloat(360))
    }

    @Test
    func poppingStatusAddsHoverBudget() {
        let width = IslandPanelController.closedPanelWidth(
            notchWidth: 224, isNotchedDisplay: true, notchStatus: .popping
        )
        #expect(width == CGFloat(224 + 88 + 18))
    }

    @Test
    @MainActor
    func panelIsSizedForTheWidestAndTallestPage() {
        let size = IslandPanelController.panelSize(
            notchSize: CGSize(width: 200, height: 32), closedHeight: 32,
            visibleWidth: 1512, hasNotch: true
        )
        // max(360, 200 + 2 * 88) + 2 * 22, plus the shadow insets.
        #expect(size.width == 420 + 2 * IslandChromeMetrics.openedShadowHorizontalInset)
        let content = IslandPageLayout.maxContentHeight(headerHeight: 32)
        #expect(size.height == 32 + content + IslandChromeMetrics.openedShadowBottomInset)

        // A narrow screen caps the island width.
        let narrow = IslandPanelController.panelSize(
            notchSize: CGSize(width: 200, height: 32), closedHeight: 32,
            visibleWidth: 300, hasNotch: true
        )
        #expect(narrow.width == 360 + 2 * IslandChromeMetrics.openedShadowHorizontalInset)
        #expect(IslandPanelController.openedPanelWidth(visibleWidth: 2000, hasNotch: false) == 520)
        #expect(IslandPanelController.openedPanelWidth(visibleWidth: 2000, hasNotch: true) == 540)
    }
}

struct NotchMetricsTests {
    @Test
    func islandClosedHeightUsesNotchHeightOnNotchedScreens() {
        #expect(NSScreen.computeIslandClosedHeight(safeAreaInsetsTop: 34, topStatusBarHeight: 37) == 34)
        #expect(NSScreen.computeIslandClosedHeight(safeAreaInsetsTop: 37, topStatusBarHeight: 34) == 37)
    }

    @Test
    func islandClosedHeightFallsBackToMenuBarHeightOnNonNotchScreen() {
        #expect(NSScreen.computeIslandClosedHeight(safeAreaInsetsTop: 0, topStatusBarHeight: 24) == 24)
    }

    @Test
    func notchWidthIsWhatTheMenuBarAreasLeaveOver() {
        let size = NSScreen.computeNotchSize(
            screenWidth: 1512, safeAreaInsetsTop: 32,
            auxiliaryLeftWidth: 650, auxiliaryRightWidth: 670
        )
        #expect(size == CGSize(width: 196, height: 32))
    }

    @Test
    func externalDisplaysGetASimulatedNotch() {
        let size = NSScreen.computeNotchSize(
            screenWidth: 2560, safeAreaInsetsTop: 0,
            auxiliaryLeftWidth: 0, auxiliaryRightWidth: 0
        )
        #expect(size == CGSize(width: NSScreen.externalDisplayNotchWidth, height: NSScreen.externalDisplayNotchHeight))
    }
}

struct IslandPageLayoutTests {
    @Test
    func pageHeightFollowsContent() {
        let header: CGFloat = 32
        // Music: art bottom below the header, time bar, controls, bottom padding.
        let music = IslandPageLayout.activityHeight(hasMusic: true, showsTimeBar: true, hasTimer: false, headerHeight: header)
        #expect(music == 111) // (8 + 64 - 32) + 12 + 14 + (6 + 30) + 9
        let musicAndTimer = IslandPageLayout.activityHeight(hasMusic: true, showsTimeBar: true, hasTimer: true, headerHeight: header)
        #expect(musicAndTimer == music + 8 + 32)
        let timerOnly = IslandPageLayout.activityHeight(hasMusic: false, showsTimeBar: false, hasTimer: true, headerHeight: header)
        #expect(timerOnly == 99) // 6 + 84 + 9
        let idle = IslandPageLayout.activityHeight(hasMusic: false, showsTimeBar: false, hasTimer: false, headerHeight: header)
        #expect(idle < timerOnly)

        #expect(IslandPageLayout.widgetsHeight(hasTiles: true, hasShelf: true) == 143) // 6 + 66 + 8 + 54 + 9
        #expect(IslandPageLayout.widgetsHeight(hasTiles: true, hasShelf: false) == 81) // 6 + 66 + 9
        // Every page fits the window's fixed page height.
        let maxHeight = IslandPageLayout.maxContentHeight(headerHeight: header)
        #expect(IslandPageLayout.widgetsHeight(hasTiles: true, hasShelf: true) <= maxHeight)
        #expect(musicAndTimer <= maxHeight)
    }

    @Test
    func pagedIslandKeepsLanesBesideTheNotch() {
        let width = IslandPageLayout.pagesWidth(notchWidth: 185)
        #expect(width - 2 * IslandPageLayout.shoulderInset >= IslandPageLayout.bodyWidth)
        #expect(IslandPageLayout.openedWidth(for: .activity, notchWidth: 180) == 404) // 360 + 2 * 22
        let wideNotch = IslandPageLayout.pagesWidth(notchWidth: 220)
        let lane = (wideNotch - 2 * IslandPageLayout.shoulderInset - 220) / 2
        #expect(lane >= IslandPageLayout.laneWidth)
    }
}
