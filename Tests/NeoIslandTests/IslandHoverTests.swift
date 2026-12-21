import AppKit
import Testing
@testable import NeoIsland

@MainActor
struct IslandHoverTests {
    @Test
    func exitingClosesOnlyHoverOpenedIslands() {
        let state = makeIslandState()
        let controller = IslandPanelController(state: state)
        let outside = NSPoint(x: 500, y: 400)
        state.notchOpen(reason: .hover)
        controller.handleMouseMoved(outside)
        #expect(state.notchStatus == .closed)
        #expect(state.isIslandTuckedAway)
        #expect(!state.isPointerOverNotch)
        state.notchOpen(reason: .click)
        controller.handleMouseMoved(outside)
        #expect(state.notchStatus == .opened)
        #expect(state.notchOpenReason == .click)
    }

    @Test
    func reentryPreservesDwellAndDisablingHoverCancelsIt() throws {
        let state = makeIslandState()
        let controller = IslandPanelController(state: state)
        state.hoverOpens = true
        controller.handleMouseMoved(.zero)
        let initial = try #require(controller.hoverTimer)
        #expect(state.notchStatus == .closed)
        #expect(state.isPointerOverNotch)
        controller.handleMouseMoved(NSPoint(x: 500, y: 400))
        #expect(controller.hoverCancelGrace != nil)
        controller.handleMouseMoved(.zero)
        #expect(controller.hoverCancelGrace == nil)
        #expect(controller.hoverTimer === initial)
        state.hoverOpens = false
        controller.handleMouseMoved(.zero)
        #expect(initial.isCancelled)
        #expect(controller.hoverTimer == nil)
    }
}
