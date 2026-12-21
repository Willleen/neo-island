import SwiftUI
import Testing
@testable import NeoIsland

@MainActor
struct IslandSwipeShearTests {
    @Test
    func slantedPullFollowsDirectionAndResetsOnRelease() {
        let state = makeIslandState()
        let panel = IslandPanelController(state: state)
        let view = IslandView(state: state)
        func scroll(_ phase: NotchScrollSample.Phase, _ dx: CGFloat, _ dy: CGFloat) {
            panel.handleScroll(.init(phase: phase, deltaX: dx, deltaY: dy), at: .zero)
        }
        #expect(state.isIslandTuckedAway)
        scroll(.began, -20, 40)
        #expect(view.isPeekingFromNotch)
        #expect(view.pullHeight > 0)
        #expect(view.swipeBottomShift == -view.pullHeight * 0.375)
        #expect(view.pullOffsetX == 0)
        scroll(.changed, 20, 0)
        #expect(view.swipeBottomShift == 0)
        scroll(.changed, 20, 0)
        #expect(view.swipeBottomShift == view.pullHeight * 0.375)
        scroll(.ended, 0, 0)
        #expect(state.notchStatus == .opened)
        #expect(view.swipeBottomShift == 0)
        scroll(.began, -20, -40)
        #expect(view.swipeBottomShift == 0)
        scroll(.ended, 0, 0)
        #expect(state.notchStatus == .closed)
        scroll(.began, 12, 30)
        scroll(.cancelled, 0, 0)
        #expect(view.swipeBottomShift == 0)
        #expect(!view.isPeekingFromNotch)
        #expect(state.isIslandTuckedAway)
    }

    @Test
    func strongPullLimitsSidewaysMotionWithoutReducingHeight() {
        let state = makeIslandState()
        state.preferences.pullStrength = 2
        let view = IslandView(state: state)
        for sign: CGFloat in [-1, 1] {
            state.setPull(40, swipeSlope: sign * 0.5)
            #expect(view.pullHeight == 80)
            #expect(view.swipeBottomShift == sign * 13.5)
        }
    }

    @Test
    func slopeClampsWithoutReclassifyingSwipes() throws {
        let limit = tan(CGFloat.pi / 6)
        for sign: CGFloat in [-1, 1] {
            let slope = try #require(IslandRubberBand.swipeSlope(for: CGSize(width: sign * 35, height: 40)))
            #expect(abs(slope - sign * limit) < 0.0001)
            #expect(NotchSwipeTracker.classify(dx: sign * 35, dy: 40) == nil)
            #expect(NotchSwipeTracker.classify(dx: sign * 22, dy: 40) == .down)
        }
        #expect(IslandRubberBand.swipeSlope(for: .zero) == nil)
    }

    @Test
    func shearKeepsTopFixedWhileHeightChanges() {
        for height: CGFloat in [32, 56, 150] {
            let projection = IslandSwipeShear(bottomShift: -8)
                .effectValue(size: CGSize(width: 320, height: height))
            #expect(CGPoint(x: 160, y: 0).applying(projection) == CGPoint(x: 160, y: 0))
            #expect(CGPoint(x: 160, y: height).applying(projection) == CGPoint(x: 152, y: height))
        }
    }

    @Test
    func sidewaysAndMouseDragsKeepTheirOwnBehavior() {
        let state = makeIslandState()
        state.revealClosedIsland()
        let view = IslandView(state: state)
        let panel = IslandPanelController(state: state)
        panel.handleScroll(.init(phase: .began, deltaX: 50, deltaY: 6), at: .zero)
        #expect(state.isManuallyHidden)
        #expect(view.swipeBottomShift == 0)
        state.revealClosedIsland()
        state.setPull(20, x: 5)
        #expect(view.pullOffsetX > 0)
        #expect(view.swipeBottomShift == 0)
    }

    @Test
    func renderedIdlePeekLeansOnlyAtTheBottom() throws {
        _ = NSApplication.shared
        let state = makeIslandState()
        state.screenLayout = IslandScreenLayout(notchWidth: 180, closedHeight: 32, hasNotch: true)
        let panel = IslandPanelController(state: state)

        func edges(_ dx: CGFloat) throws -> (top: CGFloat, bottom: CGFloat) {
            panel.handleScroll(.init(phase: .began, deltaX: dx, deltaY: 80), at: .zero)
            let view = IslandView(state: state).frame(width: 440, height: 205)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            func center(_ y: Int) throws -> CGFloat {
                let opaque = (0..<image.width).filter {
                    (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.8
                }
                let left = try #require(opaque.first)
                let right = try #require(opaque.last)
                return CGFloat(left + right) / 4
            }
            return try (center(2), center(90))
        }
        let left = try edges(-40)
        let straight = try edges(0)
        let right = try edges(40)
        #expect(abs(left.top - right.top) < 1)
        #expect((4...5.5).contains(straight.bottom - left.bottom))
        #expect((4...5.5).contains(right.bottom - straight.bottom))
    }
}
