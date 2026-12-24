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
    }

    @Test
    func pausedTimerStillOwnsClosedIsland() {
        let paused = running.paused(at: Date())
        let activity = IslandActivityResolver.closedActivity(timer: paused, timerEnabled: true)
        #expect(activity?.kind == .timer)
        #expect(activity?.symbolName == "pause.fill")
    }

    @Test
    func finishedTimerShowsDoneWithoutRepeatingAlert() {
        let finished = running.finishedIfDue(at: Date().addingTimeInterval(301))
        let activity = IslandActivityResolver.closedActivity(
            timer: finished,
            timerEnabled: true,
            finishedLabel: "Done"
        )
        #expect(activity?.kind == .timer)
        #expect(activity?.symbolName == "bell.fill")
        #expect(activity?.content == .text("Done"))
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
    private let notice = IslandCompactActivity(
        kind: .notice, symbolName: "checkmark.circle.fill", tint: IslandActivityPalette.notice, content: .text("Saved")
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
            transient: notice
        )
        #expect(withTimer?.kind == .notice)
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
    func transientCenterShowsMergesClampsAndAutoDismisses() async throws {
        #expect(IslandTransientActivityCenter.defaultDuration <= 2.0)
        #expect(IslandTransientActivityCenter.clampedDuration(5.0) == IslandTransientActivityCenter.maximumDuration)
        #expect(IslandTransientActivityCenter.clampedDuration(0.01) == 0.1)

        let center = IslandTransientActivityCenter()
        center.show(notice, duration: 0.2)
        #expect(center.current?.kind == .notice)

        // Rapid second trigger merges and replaces the current notice.
        let updated = IslandCompactActivity(
            kind: .notice, symbolName: "checkmark.circle.fill", tint: IslandActivityPalette.notice, content: .text("Updated")
        )
        center.show(updated, duration: 0.1)
        #expect(center.current == updated)

        // Wait with generous headroom for parallel test load.
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while center.current != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(center.current == nil)

        center.show(notice, duration: 1.5)
        center.dismiss()
        #expect(center.current == nil)
    }
}
