// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/AppModelSessionListTests.swift
// (timerFinishingInFullscreenStaysTuckedUntilDesktopReturns and the timer
// half of activityOpeningAndApprovalDuringMusicPageTurn) — GPL-3.0, see
// LICENSE. Agent sessions and approvals are left out.

import Foundation
import Testing
@testable import NeoIsland

@MainActor
struct IslandStateRoutingTests {
    @Test
    func timerFinishingInFullscreenStaysTuckedUntilDesktopReturns() {
        let fullscreen = FakeFullscreen()
        let state = makeIslandState(fullscreen: fullscreen)
        #expect(state.notchStatus == .closed)
        fullscreen.isFullscreen = true
        state.fullscreenHiding.refresh()
        state.handleCountdownFinished()
        #expect(state.notchStatus == .closed)
        #expect(state.isIslandTuckedAway)
        fullscreen.isFullscreen = false
        state.fullscreenHiding.refresh()
        #expect(!state.fullscreenHiding.hidesIsland)
    }

    @Test
    func openingOnARunningTimerLeadsWithTheTimer() {
        let state = makeIslandState()
        state.countdown.isEnabled = true
        let now = Date()
        state.countdown.apply(.started(duration: 60, at: now), at: now)
        state.resetIslandPage()
        #expect(state.page == .activity)
        #expect(state.openedOnTimer)
        #expect(!state.showsMusicHero)
    }
}
