// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/CountdownTimerTests.swift (IslandActivityResolverTests),
// NowPlayingAndLockScreenTests.swift (ActivityPriorityTests) and
// SystemActivityTests.swift (TransientActivityPriorityTests) — GPL-3.0, see
// LICENSE. neo-island's resolver has no agent sessions or unlock flourish,
// so the "approval / unlock beats …" expectations are left out.

import Foundation
import Testing
@testable import NeoIsland

struct IslandActivityResolverTests {
    private let running = CountdownTimerState.started(duration: 300, at: Date())

    @Test
    func runningTimerOwnsClosedIsland() {
        let activity = IslandActivityResolver.closedActivity(
            timer: running,
            timerEnabled: true,
            finishedLabel: "Done"
        )
        #expect(activity?.kind == .timer)
        #expect(activity?.content == .countdown(running))
        #expect(activity?.isAlerting == false)
    }

    @Test
    func pausedTimerStillOwnsClosedIsland() {
        let paused = running.paused(at: Date())
        let activity = IslandActivityResolver.closedActivity(timer: paused, timerEnabled: true)
        #expect(activity?.kind == .timer)
        #expect(activity?.symbolName == "pause.fill")
    }

    @Test
    func finishedTimerAlerts() {
        let finished = running.finishedIfDue(at: Date().addingTimeInterval(301))
        let activity = IslandActivityResolver.closedActivity(
            timer: finished,
            timerEnabled: true,
            finishedLabel: "Done"
        )
        #expect(activity?.content == .text("Done"))
        #expect(activity?.isAlerting == true)
    }

    @Test
    func disabledOrIdleTimerShowsIdleBars() {
        #expect(IslandActivityResolver.closedActivity(
            timer: running, timerEnabled: false, finishedLabel: "Done"
        ) == nil)
        #expect(IslandActivityResolver.closedActivity(
            timer: nil, timerEnabled: true, finishedLabel: "Done"
        ) == nil)
    }

    @Test
    @MainActor
    func closedPillWidensForActivity() {
        let activity = IslandActivityResolver.closedActivity(
            timer: running, timerEnabled: true, finishedLabel: "Done"
        )
        let plain = V6ClosedPill(
            mode: .idle, layout: .macbook, height: 32, physicalNotchWidth: 224,
            minWidth: 70, background: .black
        )
        var withTimer = plain
        withTimer.activity = activity

        #expect(plain.resolvedWidth == 312)
        #expect(withTimer.resolvedWidth > plain.resolvedWidth)
        #expect(V6ClosedPill.macbookWingWidth(activity: nil, height: 32) == V6ClosedPill.defaultWingWidth)
    }
}

struct ActivityPriorityTests {
    private let playing = NowPlayingInfo(
        source: .music, title: "Song", isPlaying: true, elapsedSampledAt: Date()
    )
    private let volume = IslandCompactActivity(
        kind: .volume, symbolName: "speaker.wave.2.fill", tint: V6Palette.paper, content: .level(0.5)
    )

    @Test
    func playingMusicOwnsClosedIsland() {
        let activity = IslandActivityResolver.closedActivity(
            timer: nil, timerEnabled: true, finishedLabel: "Done",
            nowPlaying: playing
        )
        #expect(activity?.kind == .nowPlaying)
        #expect(activity?.content == .equalizer(isPlaying: true))
    }

    @Test
    func pausedMusicDoesNotTakeOver() {
        var paused = playing
        paused.isPlaying = false
        let activity = IslandActivityResolver.closedActivity(
            timer: nil, timerEnabled: true, finishedLabel: "Done",
            nowPlaying: paused
        )
        #expect(activity == nil)
    }

    @Test
    func timerBeatsMusic() {
        let timer = CountdownTimerState.started(duration: 60, at: Date())
        let withTimer = IslandActivityResolver.closedActivity(
            timer: timer, timerEnabled: true, finishedLabel: "Done",
            nowPlaying: playing
        )
        #expect(withTimer?.kind == .timer)
    }

    @Test
    func transientBeatsTimer() {
        let timer = CountdownTimerState.started(duration: 60, at: Date())
        let withTimer = IslandActivityResolver.closedActivity(
            timer: timer, timerEnabled: true, finishedLabel: "Done",
            transient: volume
        )
        #expect(withTimer?.kind == .volume)
    }

    @Test
    func upcomingEventBeatsMusicButNotTimer() {
        let event = IslandCompactActivity(
            kind: .calendar, symbolName: "calendar", tint: IslandActivityPalette.calendar, content: .text("in 5m")
        )
        let activity = IslandActivityResolver.closedActivity(
            timer: nil, timerEnabled: true, finishedLabel: "Done",
            nowPlaying: playing, upcomingEvent: event
        )
        #expect(activity?.kind == .calendar)

        let timer = CountdownTimerState.started(duration: 60, at: Date())
        let withTimer = IslandActivityResolver.closedActivity(
            timer: timer, timerEnabled: true, upcomingEvent: event
        )
        #expect(withTimer?.kind == .timer)
    }

    @Test
    @MainActor
    func transientCenterShowsAndDismisses() {
        let center = IslandTransientActivityCenter()
        center.show(volume)
        #expect(center.current?.kind == .volume)
        center.dismiss()
        #expect(center.current == nil)
    }
}
