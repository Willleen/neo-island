import AppKit
import Testing
@testable import NeoIsland

@MainActor
struct IslandMotionTests {
    @Test
    func verticalSwipeTracksFromRestAndCanReverse() {
        let state = makeIslandState()
        state.preferences.swipeGesturesEnabled = true
        let panel = IslandPanelController(state: state)
        func scroll(_ phase: NotchScrollSample.Phase, _ dy: CGFloat) {
            panel.handleScroll(.init(phase: phase, deltaX: 0, deltaY: dy), at: .zero)
        }
        scroll(.began, 0)
        scroll(.changed, 40)
        #expect(state.pullOffset > 0)
        #expect(state.notchStatus == .closed)
        scroll(.changed, -30)
        scroll(.ended, 0)
        #expect(state.notchStatus == .closed)
        #expect(!state.isPulling)
        scroll(.began, 50)
        scroll(.cancelled, 0)
        #expect(!state.isPulling)
        #expect(state.notchStatus == .closed)
        scroll(.began, 36)
        scroll(.ended, 0)
        #expect(state.notchStatus == .opened)
        scroll(.began, -40)
        #expect(state.pullOffset < 0)
        scroll(.ended, 0)
        #expect(state.notchStatus == .closed)
        #expect(state.playsLanding)
    }

    @Test
    func interruptedDragClearsOffsetsAndLanding() {
        let state = makeIslandState()
        state.isPointerOverNotch = true
        state.isPressed = true
        state.setPull(15, x: 8)
        state.notchOpen(reason: .click)
        #expect(!state.isPointerOverNotch && !state.isPressed && !state.isPulling)
        #expect(state.pullOffset == 0 && state.pullOffsetX == 0)
        state.notchClose(byGesture: true)
        #expect(state.playsLanding)
        state.notchOpen(reason: .click)
        state.notchClose()
        #expect(!state.playsLanding)
    }

    @Test
    func bootCannotReopenAfterManualClose() async throws {
        let state = makeIslandState()
        state.performBootAnimation()
        state.notchOpen(reason: .click)
        state.notchClose()
        try await Task.sleep(for: .milliseconds(650))
        #expect(state.notchStatus == .closed)
    }

    @Test
    func activityPopRespectsHiddenAndPressedStates() {
        let state = makeIslandState()
        state.isManuallyHidden = true
        state.notchPop()
        #expect(state.notchStatus == .closed)
        state.isManuallyHidden = false
        state.isPressed = true
        state.notchPop()
        #expect(state.notchStatus == .closed)
    }
}
