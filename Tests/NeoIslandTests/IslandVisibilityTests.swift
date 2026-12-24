import Foundation
import Testing
@testable import NeoIsland

@MainActor
struct IslandVisibilityTests {
    let paused = NowPlayingInfo(source: .system, title: "Song", isPlaying: false, elapsedSampledAt: .now)

    @Test
    func idleIsHiddenButCanBeOpenedAndRevealed() {
        let state = makeIslandState()
        #expect(state.isIdle && state.isIslandTuckedAway)
        #expect(!state.isManuallyHidden)
        state.handleNotchSwipe(.left)
        #expect(!state.isIslandTuckedAway)
        state.toggleOverlay()
        #expect(state.notchStatus == .opened)
        state.toggleOverlay()
        #expect(state.isIslandTuckedAway)
    }

    @Test
    func pauseExpiresAfterTwoMinutesAndRepeatedSamplesDoNotExtendIt() async throws {
        let state = makeIslandState()
        #expect(state.nowPlaying.pausedGraceMinutes == 2)
        state.nowPlaying.applyDebugTrack(paused, at: Date().addingTimeInterval(-119.5))
        #expect(state.islandClosedActivity()?.content == .equalizer(isPlaying: false))
        state.nowPlaying.applyDebugTrack(paused)
        #expect(!state.isIslandTuckedAway)
        state.notchOpen(reason: .click)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !state.isIdle, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(state.isIdle)
        state.activityVisibilityChanged(idle: state.isIdle)
        #expect(state.notchStatus == .closed && state.isIslandTuckedAway)
        state.nowPlaying.applyDebugTrack(paused.togglingPlayback(at: .now))
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func resumeCancelsPendingHide() async throws {
        let state = makeIslandState()
        state.nowPlaying.applyDebugTrack(paused, at: Date().addingTimeInterval(-119.8))
        state.nowPlaying.applyDebugTrack(paused.togglingPlayback(at: .now))
        try await Task.sleep(for: .milliseconds(350))
        #expect(!state.nowPlaying.isPausedBeyondGrace)
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func timerAndOpenShelfSurviveMusicExpiry() {
        let state = makeIslandState()
        state.nowPlaying.applyDebugTrack(paused, at: Date().addingTimeInterval(-121))
        #expect(state.isIslandTuckedAway)
        state.countdown.isEnabled = true
        state.countdown.apply(.started(duration: 120, at: .now), at: .now)
        #expect(!state.isIslandTuckedAway)
        state.notchOpen(reason: .click)
        state.page = .widgets
        state.countdown.apply(nil, at: .now)
        #expect(state.isIdle)
        state.activityVisibilityChanged(idle: true)
        #expect(state.notchStatus == .opened)
    }

    @Test
    func cancelledSpaceChangePreservesOpenIsland() async throws {
        let fullscreen = FakeFullscreen()
        let state = makeIslandState(fullscreen: fullscreen)
        defer { state.fullscreenHiding.stop() }
        state.notchOpen(reason: .click)
        fullscreen.isFullscreen = true
        state.fullscreenHiding.refreshSoon(spaceChanged: true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(state.notchStatus == .opened)
        fullscreen.isFullscreen = false
        state.fullscreenHiding.refreshSoon(spaceChanged: true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(state.notchStatus == .opened)
        fullscreen.isFullscreen = true
        state.fullscreenHiding.refreshSoon(spaceChanged: true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(state.notchStatus == .closed && state.fullscreenHiding.hidesIsland)
    }
}
