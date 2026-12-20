// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/V6ClosedPillTests.swift and
// OpenedIslandSurfaceShapeTests.swift — GPL-3.0, see LICENSE. neo-island's
// pill takes `minWidth` / `background` instead of label and right slot.

import SwiftUI
import Testing
@testable import NeoIsland

struct V6ClosedPillTests {
    @Test
    @MainActor
    func reportsRenderedWidthForPanelMorphing() {
        let macbookPill = V6ClosedPill(
            mode: .idle,
            layout: .macbook,
            height: 32,
            physicalNotchWidth: 224,
            minWidth: 70,
            background: .black
        )
        let externalPill = V6ClosedPill(
            mode: .idle,
            layout: .external,
            height: 32,
            physicalNotchWidth: 0,
            minWidth: 70,
            background: .black
        )

        #expect(macbookPill.resolvedWidth == 312)
        #expect(externalPill.resolvedWidth == 70)
    }

    @Test
    @MainActor
    func macbookWidthMatchesThePanelHitWidth() {
        let pill = V6ClosedPill(
            mode: .idle, layout: .macbook, height: 32, physicalNotchWidth: 200,
            minWidth: 70, background: .black
        )
        let hitWidth = IslandPanelController.closedPanelWidth(
            notchWidth: 200, isNotchedDisplay: true, notchStatus: .closed,
            wingWidth: V6ClosedPill.macbookWingWidth(activity: nil, height: 32)
        )
        #expect(pill.resolvedWidth == hitWidth)
    }
}

struct OpenedIslandSurfaceShapeTests {
    @Test
    func bothCornerRadiiParticipateInTheMorphAnimation() {
        var shape = OpenedIslandSurfaceShape(
            topProfile: .notch,
            topCornerRadius: 0,
            bottomCornerRadius: 16
        )

        shape.animatableData = AnimatablePair(22, 22)

        #expect(shape.topCornerRadius == 22)
        #expect(shape.bottomCornerRadius == 22)
    }

    @Test
    func pathsFillTheirRect() {
        let rect = CGRect(x: 0, y: 0, width: 300, height: 120)
        let notch = OpenedIslandSurfaceShape(topProfile: .notch).path(in: rect).boundingRect
        let topBar = OpenedIslandSurfaceShape(topProfile: .topBar).path(in: rect).boundingRect
        #expect(abs(notch.width - rect.width) < 0.5)
        #expect(abs(notch.height - rect.height) < 0.5)
        #expect(abs(topBar.width - rect.width) < 0.5)
        #expect(abs(topBar.height - rect.height) < 0.5)
    }

    @Test
    func closedPillShoulderStaysInsideItsRect() {
        let rect = CGRect(x: 0, y: 0, width: 312, height: 32)
        let shape = V6ClosedPillShape(shoulderRadius: V6ClosedPillShape.notchShoulderRadius)
        let bounds = shape.path(in: rect).boundingRect
        #expect(bounds.minX >= rect.minX - 0.01)
        #expect(bounds.maxX <= rect.maxX + 0.01)
        #expect(abs(bounds.height - rect.height) < 0.5)
    }
}
