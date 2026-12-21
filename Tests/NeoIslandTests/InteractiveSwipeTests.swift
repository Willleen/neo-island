import SwiftUI
import Testing
@testable import NeoIsland

@MainActor
struct InteractiveSwipeTests {
    private let state: IslandState
    private let controller: IslandPanelController

    init() {
        let model = makeIslandState()
        state = model
        controller = IslandPanelController(state: model)
    }

    private func send(_ phase: NotchScrollSample.Phase, _ x: CGFloat = 0,
                      _ y: CGFloat = 0, ms: Double = 0) {
        controller.handleScroll(.init(phase: phase, deltaX: x, deltaY: y, timestamp: ms / 1000), at: .zero)
    }

    @Test
    func ambiguousInputNeitherStretchesNorOpens() {
        send(.began, 3, 4)
        #expect(!state.isPulling)
        send(.changed, 32, 36)
        #expect(!state.isPulling)
        #expect(controller.swipeTracker.axis == nil)
        send(.ended)
        #expect(state.notchStatus == .closed)
        send(.began, 35, 40)
        send(.changed, 0, 15)
        #expect(state.isPulling)
        send(.ended)
        #expect(state.notchStatus == .opened)
    }

    @Test
    func verticalLockSurvivesLateralDriftAndResets() {
        send(.began, 2, 10)
        send(.changed, 70, 30)
        #expect(state.isPulling && !state.isManuallyHidden)
        send(.ended)
        #expect(state.notchStatus == .opened)
        send(.began, 14, -2)
        send(.changed, 50, -100)
        #expect(!state.isPulling && state.pagePreview != nil)
        send(.ended)
        #expect(state.page == .widgets && state.notchStatus == .opened)
        #expect(controller.swipeTracker.axis == nil)
    }

    @Test
    func shortFlickStillOpensAndClosesWithoutTurningPages() {
        send(.began)
        send(.changed, 20, 0, ms: 25)
        send(.ended, ms: 32)
        #expect(!state.isManuallyHidden)
        send(.began)
        send(.changed, 3, 20, ms: 25)
        send(.ended, ms: 32)
        #expect(state.notchStatus == .opened)
        send(.began)
        send(.changed, 20, 0, ms: 25)
        #expect(state.page == .activity)
        send(.ended, ms: 32)
        #expect(state.page == .activity && state.pagePreview == nil)
        send(.began)
        send(.changed, 0, -20, ms: 25)
        send(.ended, ms: 32)
        #expect(state.notchStatus == .closed)
    }

    @Test
    func pageDistanceBoundariesInBothDirections() {
        state.notchOpen(reason: .click)
        for (distance, duration) in [(60, 180.0), (32, 40.0)] {
            for sign: CGFloat in [1, -1] {
                let start = state.page
                for travel in [distance - 1, distance] {
                    send(.began)
                    send(.changed, sign * CGFloat(travel), ms: duration)
                    #expect(state.page == start && state.pagePreview != nil)
                    send(.ended, ms: duration + 5)
                    #expect(state.pagePreview == nil)
                    #expect((state.page != start) == (travel == distance))
                }
            }
        }
    }

    @Test
    func verticalAndClosedHorizontalThresholdsStayUnchanged() {
        send(.began, 0, 36)
        send(.ended)
        #expect(state.notchStatus == .opened)
        send(.began)
        send(.changed, 0, -16, ms: 20)
        send(.ended, ms: 26)
        #expect(state.notchStatus == .closed)
        state.revealClosedIsland()
        send(.began, 36)
        #expect(state.isManuallyHidden)
        send(.ended)
        send(.began, -36)
        #expect(!state.isManuallyHidden && !state.isIslandTuckedAway)
    }

    @Test
    func tinySlowPausedAndReversedFlicksDoNotCommit() {
        for (distance, move, end) in [(12, 8, 10), (20, 48, 60), (24, 20, 132)] {
            send(.began)
            send(.changed, 0, CGFloat(distance), ms: Double(move))
            send(.ended, ms: Double(end))
            #expect(state.notchStatus == .closed)
        }
        send(.began)
        send(.changed, 0, 60, ms: 30)
        send(.changed, 0, -16, ms: 50)
        send(.ended, ms: 54)
        #expect(state.notchStatus == .closed && !state.isPulling)
    }

    @Test
    func scrubReturnCancelAndBoundary() {
        state.notchOpen(reason: .click)
        let width = IslandPageLayout.openedWidth(for: .activity, notchWidth: state.screenLayout.notchWidth)
        send(.began, -100)
        #expect(state.pagePosition == 1)
        send(.ended)
        send(.began, width / 2)
        #expect(state.page == .activity)
        #expect(state.pagePosition == 0.5)
        send(.changed, -width / 2)
        send(.ended)
        #expect(state.page == .activity && state.pagePreview == nil)
        send(.began, width * 2)
        #expect(state.pagePosition == 0)
        send(.cancelled)
        #expect(state.pagePosition == 1 && state.pagePreview == nil)
        send(.began, 100, ms: 10)
        send(.changed, -20, ms: 30)
        send(.ended, ms: 40)
        #expect(state.page == .activity)
        send(.began, 60)
        send(.ended)
        #expect(state.page == .widgets)
        send(.began, -60)
        send(.ended)
        #expect(state.page == .activity)
    }

    @Test
    func interruptingPreviewClearsIt() {
        state.notchOpen(reason: .click)
        send(.began, 60)
        state.preferences.swipeGesturesEnabled = false
        send(.ended)
        #expect(state.pagePreview == nil && state.page == .activity)
        state.preferences.swipeGesturesEnabled = true
        send(.began, 60)
        state.notchClose()
        send(.ended)
        #expect(state.pagePreview == nil && state.notchStatus == .closed)
        #expect(!state.isManuallyHidden)
    }

    @Test
    func fileDragCannotTurnPageAndNoMomentumCanReopenIt() {
        state.notchOpen(reason: .click)
        send(.began, 60)
        state.beginFileDrag()
        send(.ended)
        #expect(state.page == .activity && state.pagePreview == nil)
        state.endFileDrag()
        send(.changed, 120)
        send(.ended)
        #expect(state.page == .activity && state.pagePreview == nil)
    }

    @Test
    func heightFollowsBothPages() {
        state.countdown.isEnabled = true
        state.countdown.apply(.started(duration: 120, at: .now), at: .now)
        state.notchOpen(reason: .click)
        func height() -> CGFloat {
            IslandPageLayout.contentHeight(for: state, headerHeight: 32)
        }
        let start = height()
        state.previewPageTurn(travel: 100, width: 200)
        let halfway = height()
        state.previewPageTurn(travel: 200, width: 200)
        let finish = height()
        #expect(start != finish)
        #expect(halfway == (start + finish) / 2)
    }
}
