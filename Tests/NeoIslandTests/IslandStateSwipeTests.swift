// Tests for IslandState's two-finger swipe state machine (open, close,
// hide into the notch, reveal) and page turns, ported from open-island's
// behaviour (https://github.com/Willleen/open-island,
// Sources/OpenIslandApp/Activities/IslandInteraction.swift) — GPL-3.0, see
// LICENSE.

import Foundation
import Testing
@testable import NeoIsland

@MainActor
struct IslandStateSwipeTests {
    @Test
    func closedSwipeDownOpens() {
        let state = makeIslandState()
        #expect(state.swipeHasEffect(.down))
        state.handleNotchSwipe(.down)
        #expect(state.notchStatus == .opened)
        #expect(state.notchOpenReason == .click)
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func closedSwipeRightHidesAndLeftRevealsOnTheNotch() {
        let state = makeIslandState()
        state.nowPlaying.applyDebugTrack(.init(
            source: .system, title: "Playing", isPlaying: true, elapsedSampledAt: .now
        ))
        #expect(state.swipeHasEffect(.right))
        state.handleNotchSwipe(.right)
        #expect(state.notchStatus == .closed)
        #expect(state.isManuallyHidden)
        #expect(state.isIslandTuckedAway)

        // Already hidden: a second swipe right does nothing.
        #expect(!state.swipeHasEffect(.right))

        #expect(state.swipeHasEffect(.left))
        state.handleNotchSwipe(.left)
        #expect(!state.isManuallyHidden)
        #expect(!state.isIslandTuckedAway)
        #expect(state.notchStatus == .closed)
    }

    @Test
    func closedIslandIgnoresLeftAndUp() {
        let state = makeIslandState()
        state.nowPlaying.applyDebugTrack(.init(
            source: .system, title: "Playing", isPlaying: true, elapsedSampledAt: .now
        ))
        #expect(!state.swipeHasEffect(.left))
        #expect(!state.swipeHasEffect(.up))
        state.handleNotchSwipe(.left)
        state.handleNotchSwipe(.up)
        #expect(state.notchStatus == .closed)
        #expect(!state.isManuallyHidden)
    }

    @Test
    func hiddenSwipeDownOpensAndUnhides() {
        let state = makeIslandState()
        state.handleNotchSwipe(.right)
        state.handleNotchSwipe(.down)
        #expect(state.notchStatus == .opened)
        #expect(!state.isManuallyHidden)
    }

    @Test
    func openedSwipeUpClosesAndDownIsIgnored() {
        let state = makeIslandState()
        state.notchOpen(reason: .click)
        #expect(!state.isIslandTuckedAway)
        #expect(!state.swipeHasEffect(.down))
        state.handleNotchSwipe(.down)
        #expect(state.notchStatus == .opened)

        #expect(state.swipeHasEffect(.up))
        state.handleNotchSwipe(.up)
        #expect(state.notchStatus == .closed)
        #expect(state.notchOpenReason == nil)
    }

    @Test
    func statusChangesAreReported() {
        let state = makeIslandState()
        var reported: [NotchStatus] = []
        state.onStatusChange = { reported.append($0) }
        state.handleNotchSwipe(.down)
        state.handleNotchSwipe(.up)
        #expect(reported == [.opened, .closed])
    }

    @Test
    func openedSwipesTurnPages() async throws {
        let state = makeIslandState()
        state.notchOpen(reason: .click)
        // Nothing playing and no widgets: opens on the activity page, the
        // right-most one.
        #expect(state.page == .activity)
        #expect(!state.swipeHasEffect(.left))
        #expect(state.swipeHasEffect(.right))

        // Fingers right → the left-hand page. Reversing direction waits a
        // couple of frames before switching.
        state.handleNotchSwipe(.right)
        #expect(state.pageMoveDirection == -1)
        #expect(state.pendingPage == .widgets)
        try await Task.sleep(for: .milliseconds(150))
        #expect(state.page == .widgets)
        #expect(state.pendingPage == nil)
        #expect(!state.swipeHasEffect(.right))

        state.handleNotchSwipe(.left)
        try await Task.sleep(for: .milliseconds(150))
        #expect(state.page == .activity)
        #expect(state.pageMoveDirection == 1)
    }

    @Test
    func toggleManualHideClosesAnOpenedIsland() {
        let state = makeIslandState()
        state.notchOpen(reason: .click)
        state.toggleManualHide()
        #expect(state.isManuallyHidden)
        #expect(state.notchStatus == .closed)
        #expect(state.isIslandTuckedAway)
        state.toggleManualHide()
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func clickTogglesAndUnhides() {
        let state = makeIslandState()
        state.toggleManualHide()
        state.toggleOverlay()
        #expect(state.notchStatus == .opened)
        #expect(!state.isManuallyHidden)
        state.toggleOverlay()
        #expect(state.notchStatus == .closed)
    }

    @Test
    func fullscreenTucksAwayAndCannotBeSwipedBack() {
        let fullscreen = FakeFullscreen()
        let state = makeIslandState(fullscreen: fullscreen)
        state.nowPlaying.applyDebugTrack(.init(
            source: .system, title: "Playing", isPlaying: true, elapsedSampledAt: .now
        ))
        state.notchOpen(reason: .click)

        // Arriving in a full-screen space closes the opened island.
        fullscreen.isFullscreen = true
        state.fullscreenHiding.refresh()
        #expect(state.notchStatus == .closed)
        #expect(state.fullscreenHiding.hidesIsland)
        #expect(state.isIslandTuckedAway)
        #expect(!state.isManuallyHidden)

        // Only the menu bar (pointer at the top edge) brings it back.
        #expect(!state.swipeHasEffect(.left))
        state.handleNotchSwipe(.left)
        #expect(state.isIslandTuckedAway)

        fullscreen.isFullscreen = false
        state.fullscreenHiding.refresh()
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func popReturnsToClosed() async throws {
        let state = makeIslandState()
        state.notchPop()
        #expect(state.notchStatus == .popping)
        #expect(!state.isIslandTuckedAway)
        try await Task.sleep(for: .milliseconds(500))
        #expect(state.notchStatus == .closed)
    }
}

@MainActor
struct IslandPreferencesTests {
    @Test
    func persistsSettings() {
        let defaults = isolatedDefaults()
        let preferences = IslandPreferences(defaults: defaults)
        #expect(!preferences.hoverOpens)
        #expect(preferences.swipeGesturesEnabled)
        #expect(preferences.pullStrength == IslandPreferences.defaultPullStrength)
        preferences.hoverOpens = true
        preferences.swipeGesturesEnabled = false
        let reloaded = IslandPreferences(defaults: defaults)
        #expect(reloaded.hoverOpens)
        #expect(!reloaded.swipeGesturesEnabled)
    }

    @Test
    func pullStrengthScalesTheShownPullAndPersists() {
        let defaults = isolatedDefaults()
        let state = makeIslandState(defaults: defaults)
        #expect(state.pullStrength == 0.55)
        state.preferences.pullStrength = 0.5
        state.setPull(40, x: 10)
        #expect(state.isPulling)
        #expect(state.pullOffset == 20)
        #expect(state.pullOffsetX == 5)
        state.endPull()
        #expect(!state.isPulling)
        #expect(state.pullOffset == 0)
        #expect(state.pullOffsetX == 0)

        state.preferences.pullStrength = 5
        #expect(state.pullStrength == 2)
        #expect(IslandPreferences(defaults: defaults).pullStrength == 2)
    }

    @Test
    func onlyFingerClosesPlayTheLandingRebound() {
        let state = makeIslandState()
        state.handleNotchSwipe(.down)
        state.handleNotchSwipe(.up)
        #expect(state.notchStatus == .closed)
        #expect(state.gestureCloseCount == 1)

        // Already closed: another finger close changes nothing.
        state.notchClose(byGesture: true)
        #expect(state.gestureCloseCount == 1)

        state.notchOpen(reason: .click)
        state.notchClose()
        #expect(state.gestureCloseCount == 1)
    }
}
