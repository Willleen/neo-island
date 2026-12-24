// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/CountdownTimerTests.swift (CountdownTimerStateTests,
// SystemClockTimerTests) — GPL-3.0, see LICENSE. Controllers get an isolated
// UserDefaults suite instead of `.standard`.

import Foundation
import Testing
@testable import NeoIsland

struct CountdownTimerStateTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test
    func runningCountsDownFromWallClock() {
        let state = CountdownTimerState.started(duration: 300, at: t0)
        #expect(state.phase == .running)
        #expect(state.remaining(at: t0) == 300)
        #expect(state.remaining(at: t0 + 120) == 180)
        #expect(state.remaining(at: t0 + 999) == 0)
        #expect(state.progress(at: t0 + 150) == 0.5)
    }

    @Test
    func pauseFreezesAndResumeContinues() {
        let paused = CountdownTimerState.started(duration: 300, at: t0).paused(at: t0 + 100)
        #expect(paused.phase == .paused)
        #expect(paused.remaining(at: t0 + 10_000) == 200)

        let resumed = paused.resumed(at: t0 + 500)
        #expect(resumed.phase == .running)
        #expect(resumed.remaining(at: t0 + 550) == 150)
    }

    @Test
    func extendAddsTimeAndRestartsWhenFinished() {
        let running = CountdownTimerState.started(duration: 60, at: t0).extended(by: 60, at: t0 + 30)
        #expect(running.remaining(at: t0 + 30) == 90)
        #expect(running.totalDuration == 120)

        let paused = CountdownTimerState.started(duration: 60, at: t0)
            .paused(at: t0 + 30)
            .extended(by: 60, at: t0 + 40)
        #expect(paused.remaining(at: t0 + 40) == 90)

        let finished = CountdownTimerState.started(duration: 60, at: t0).finishedIfDue(at: t0 + 61)
        let restarted = finished.extended(by: 60, at: t0 + 100)
        #expect(restarted.phase == .running)
        #expect(restarted.remaining(at: t0 + 100) == 60)
    }

    @Test
    func finishesOnlyWhenDue() {
        let state = CountdownTimerState.started(duration: 60, at: t0)
        #expect(state.finishedIfDue(at: t0 + 59) == state)

        let finished = state.finishedIfDue(at: t0 + 60)
        #expect(finished.phase == .finished)
        #expect(finished.finishedAt == t0 + 60)
        #expect(finished.remaining(at: t0 + 60) == 0)
    }

    @Test
    func formatsLikeTheIPhoneTimer() {
        #expect(CountdownTimerState.format(0) == "00:00")
        #expect(CountdownTimerState.format(0.2) == "00:01")
        #expect(CountdownTimerState.format(59.5) == "01:00")
        #expect(CountdownTimerState.format(25 * 60) == "25:00")
        #expect(CountdownTimerState.format(3600) == "1:00:00")
        #expect(CountdownTimerState.format(3725) == "1:02:05")
    }
}

struct SystemClockTimerTests {
    private let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private static func isolatedDefaults() -> UserDefaults {
        UserDefaults(suiteName: "SystemClockTimerTests.\(UUID().uuidString)")!
    }

    private func prefs(_ timers: [[String: Any]]) -> [String: Any] {
        ["MTTimers": ["MTTimers": timers], "MTTimerModifiedDate": now]
    }

    @Test
    func readsRunningPausedAndIdleTimers() {
        let running: [String: Any] = [
            "MTTimerState": 3,
            "MTTimerDuration": 900,
            "MTTimerFireTime": ["$MTTimerDate": ["MTTimerTimeDate": now + 600]],
        ]
        let paused: [String: Any] = [
            "MTTimerState": 2,
            "MTTimerDuration": ["$MTTimerTimeInterval": ["MTTimerTimeInterval": 900]],
            "MTTimerFireTime": ["$MTTimerTimeInterval": ["MTTimerTimeInterval": 818.48]],
        ]
        let idle: [String: Any] = [
            "MTTimerState": 1,
            "MTTimerFireTime": ["$MTTimerTimeInterval": ["MTTimerTimeInterval": 300]],
        ]

        let runningState = SystemClockTimerParser.activeTimer(in: prefs([idle, paused, running]))?
            .countdownState(at: now)
        #expect(runningState?.phase == .running)
        #expect(runningState?.endDate == now + 600)
        #expect(runningState?.totalDuration == 900)

        let pausedState = SystemClockTimerParser.activeTimer(in: prefs([idle, paused]))?
            .countdownState(at: now)
        #expect(pausedState?.phase == .paused)
        #expect(pausedState?.pausedRemaining == 818.48)
        #expect(pausedState?.totalDuration == 900)

        #expect(SystemClockTimerParser.activeTimer(in: prefs([idle])) == nil)
        #expect(SystemClockTimerParser.activeTimer(in: [String: Any]()) == nil)
    }

    @Test
    @MainActor
    func stoppingMonitorKeepsTimerCleared() async throws {
        let (reads, readStarted) = AsyncStream.makeStream(
            of: CheckedContinuation<SystemClockTimer?, Never>.self
        )
        let (published, timerPublished) = AsyncStream.makeStream(of: TimeInterval.self)
        let controller = CountdownTimerController(defaults: Self.isolatedDefaults()) {
            await withCheckedContinuation { result in
                if case .terminated = readStarted.yield(result) {
                    result.resume(returning: nil)
                }
            }
        }
        controller.onPresenceChange = {
            if let remaining = controller.state?.pausedRemaining {
                timerPublished.yield(remaining)
            }
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(2))
            readStarted.finish()
            timerPublished.finish()
        }
        defer {
            timeout.cancel()
            readStarted.finish()
            controller.onPresenceChange = nil
            controller.stop()
        }

        var readIterator = reads.makeAsyncIterator()
        var publishedIterator = published.makeAsyncIterator()
        controller.start()
        let cancelledRead = try #require(await readIterator.next())
        controller.stop()
        #expect(controller.state == nil)
        cancelledRead.resume(returning: SystemClockTimer(state: .paused, duration: 60, remaining: 30))

        controller.start()
        let restartedRead = try #require(await readIterator.next())
        restartedRead.resume(returning: SystemClockTimer(state: .paused, duration: 60, remaining: 60))
        #expect(await publishedIterator.next() == 60)
        #expect(controller.state?.pausedRemaining == 60)
    }

    @Test
    @MainActor
    func showsDoneBrieflyWhenClockResetsTimerAsItFires() {
        #expect(CountdownTimerController.alertDuration <= 2)
        let controller = CountdownTimerController(defaults: Self.isolatedDefaults())
        var finishCount = 0
        controller.onFinish = { finishCount += 1 }

        controller.apply(.started(duration: 60, at: now), at: now)
        #expect(controller.state?.phase == .running)

        // Clock resets the timer to idle right as it fires.
        controller.apply(nil, at: now + 60.5)
        #expect(controller.state?.phase == .finished)
        #expect(finishCount == 1)

        controller.apply(nil, at: now + 61.5)
        #expect(controller.state?.phase == .finished)
        #expect(finishCount == 1)

        controller.apply(nil, at: now + 60 + CountdownTimerController.alertDuration + 0.1)
        #expect(controller.state == nil)
    }

    @Test
    @MainActor
    func cancellingInClockClearsWithoutDone() {
        let controller = CountdownTimerController(defaults: Self.isolatedDefaults())
        var finishCount = 0
        controller.onFinish = { finishCount += 1 }
        controller.apply(.started(duration: 600, at: now), at: now)
        controller.apply(nil, at: now + 30)
        #expect(controller.state == nil)
        #expect(finishCount == 0)
    }

    @Test
    @MainActor
    func acknowledgeKeepsDoneAway() {
        let controller = CountdownTimerController(defaults: Self.isolatedDefaults())
        let state = CountdownTimerState.started(duration: 60, at: now)
        controller.apply(state, at: now + 61)
        #expect(controller.isAlerting)
        controller.acknowledge()
        controller.apply(state, at: now + 62)
        #expect(controller.state == nil)
    }
}
