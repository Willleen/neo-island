// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/IslandInteractionTests.swift (NotchSwipeTrackerTests,
// FullscreenHidingTests, IslandRubberBandTests) — GPL-3.0, see LICENSE.
// Hide-when-idle and the manual hide / reveal signatures don't exist in
// neo-island; its hide / reveal state machine is covered in
// IslandStateSwipeTests.swift.

import AppKit
import Foundation
import Testing
@testable import NeoIsland

struct NotchSwipeTrackerTests {
    @Test
    func classifiesDominantAxis() {
        #expect(NotchSwipeTracker.classify(dx: -50, dy: 4) == .left)
        #expect(NotchSwipeTracker.classify(dx: 50, dy: -4) == .right)
        #expect(NotchSwipeTracker.classify(dx: 3, dy: 45) == .down)
        #expect(NotchSwipeTracker.classify(dx: 3, dy: -45) == .up)
        // Too short, or too diagonal.
        #expect(NotchSwipeTracker.classify(dx: -20, dy: 0) == nil)
        #expect(NotchSwipeTracker.classify(dx: 40, dy: 38) == nil)
    }

    @Test
    func firesOncePerGesture() {
        var tracker = NotchSwipeTracker()
        #expect(tracker.handle(NotchScrollSample(phase: .began, deltaX: -10, deltaY: 0)) == nil)
        #expect(tracker.handle(NotchScrollSample(phase: .changed, deltaX: -30, deltaY: 1)) == .left)
        #expect(tracker.handle(NotchScrollSample(phase: .changed, deltaX: -30, deltaY: 1)) == nil)
        #expect(tracker.handle(NotchScrollSample(phase: .ended, deltaX: 0, deltaY: 0)) == nil)

        #expect(tracker.handle(NotchScrollSample(phase: .began, deltaX: 0, deltaY: 20)) == nil)
        #expect(tracker.handle(NotchScrollSample(phase: .changed, deltaX: 0, deltaY: 20)) == .down)
    }

    @Test
    func ignoresChangesWithoutBegin() {
        var tracker = NotchSwipeTracker()
        #expect(tracker.handle(NotchScrollSample(phase: .changed, deltaX: 80, deltaY: 0)) == nil)
        #expect(tracker.handle(NotchScrollSample(phase: .other, deltaX: 80, deltaY: 0)) == nil)
    }

    @Test
    func classifiesExactlyAtThresholdAndDominance() {
        let t = NotchSwipeTracker.threshold
        let d = NotchSwipeTracker.dominance
        #expect(NotchSwipeTracker.classify(dx: t, dy: 0) == .right)
        #expect(NotchSwipeTracker.classify(dx: t - 0.1, dy: 0) == nil)
        #expect(NotchSwipeTracker.classify(dx: 0, dy: -t) == .up)
        // The dominant axis must beat the other by `dominance`.
        #expect(NotchSwipeTracker.classify(dx: 70, dy: 70 / d) == .right)
        #expect(NotchSwipeTracker.classify(dx: 70, dy: 70 / d + 1) == nil)
        #expect(NotchSwipeTracker.classify(dx: 0, dy: 0) == nil)
    }

    @Test
    func resetForgetsTravelAndFiring() {
        var tracker = NotchSwipeTracker()
        _ = tracker.handle(NotchScrollSample(phase: .began, deltaX: 50, deltaY: 0))
        #expect(tracker.hasFiredInGesture)
        tracker.reset()
        #expect(!tracker.hasFiredInGesture)
        #expect(tracker.total == .zero)
    }
}

struct FullscreenHidingTests {
    private let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)

    private func reveal(_ isRevealed: Bool, y: CGFloat, x: CGFloat = 700, keeps: Bool = false) -> Bool {
        FullscreenHidingController.revealState(
            isRevealed: isRevealed,
            pointer: NSPoint(x: x, y: y),
            screenFrame: screen,
            menuBarHeight: 37,
            keepsRevealed: keeps
        )
    }

    @Test
    func revealsAtTopEdgeAndHidesBelowMenuBar() {
        #expect(!reveal(false, y: 960))
        #expect(reveal(false, y: 981))
        #expect(reveal(true, y: 950))
        #expect(!reveal(true, y: 900))
        #expect(reveal(true, y: 600, keeps: true))
        // Pointer on another display.
        #expect(!reveal(true, y: 981, x: 2000))
    }

    @Test
    @MainActor
    func desktopChangesHideOnlyOnArrivalInFullscreen() {
        let defaults = UserDefaults(suiteName: "fullscreen-arrival-\(UUID().uuidString)")!
        var fullscreen = false
        let controller = FullscreenHidingController(defaults: defaults) { _ in fullscreen }
        var arrivals = 0
        controller.onEnterFullscreen = { arrivals += 1 }

        controller.refresh()
        controller.refresh()
        #expect(!controller.hidesIsland)
        #expect(arrivals == 0)

        fullscreen = true
        controller.refresh()
        controller.refresh()
        #expect(controller.hidesIsland)
        #expect(arrivals == 1)

        fullscreen = false
        controller.refresh()
        #expect(!controller.hidesIsland)
        #expect(arrivals == 1)
    }

    @Test
    @MainActor
    func overlappingRefreshRequestsShareProbesAndStopCancelsRetries() async throws {
        let defaults = UserDefaults(suiteName: "fullscreen-probes-\(UUID().uuidString)")!
        let (probes, events) = AsyncStream.makeStream(of: ContinuousClock.Instant.self)
        var probeCount = 0
        let controller = FullscreenHidingController(defaults: defaults) { _ in
            probeCount += 1
            events.yield(.now)
            return true
        }
        var iterator = probes.makeAsyncIterator()
        for _ in 0..<10 {
            controller.refreshSoon()
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(2))
            events.finish()
        }
        defer { timeout.cancel() }

        let first = try #require(await iterator.next())
        let second = try #require(await iterator.next())
        #expect(first.duration(to: second) >= .milliseconds(45))
        #expect(controller.isFullscreen)
        controller.stop()

        let probesAtStop = probeCount
        try await Task.sleep(for: .milliseconds(200))
        #expect(probeCount == probesAtStop)
        #expect(!controller.isFullscreen)
    }
}

struct IslandRubberBandTests {
    @Test
    func offsetFollowsAtFirstThenResists() {
        let small = IslandRubberBand.offset(10, dimension: 60)
        let large = IslandRubberBand.offset(400, dimension: 60)
        #expect(small > 4 && small < 10)
        #expect(large < 60)
        #expect(IslandRubberBand.offset(-10, dimension: 60) == -small)
        #expect(IslandRubberBand.offset(0, dimension: 60) == 0)
    }

    @Test
    func closedIslandOpensOnceDraggedFarEnough() {
        let short = IslandRubberBand.pull(forDrag: 20, isOpened: false)
        let long = IslandRubberBand.pull(forDrag: 160, isOpened: false)
        #expect(!IslandRubberBand.isPastThreshold(short, isOpened: false))
        #expect(IslandRubberBand.isPastThreshold(long, isOpened: false))
    }

    @Test
    func openedIslandFollowsUpwardDragAndCloses() {
        let pull = IslandRubberBand.pull(forDrag: -60, isOpened: true)
        #expect(abs(pull + 48) < 0.001)
        #expect(IslandRubberBand.isPastThreshold(pull, isOpened: true))
        #expect(IslandRubberBand.pull(forDrag: -500, isOpened: true) == -IslandRubberBand.maxCollapsePull)
        #expect(!IslandRubberBand.isPastThreshold(IslandRubberBand.pull(forDrag: -30, isOpened: true), isOpened: true))
    }

    @Test
    func trackerExposesTravelWhileTracking() {
        var tracker = NotchSwipeTracker()
        _ = tracker.handle(NotchScrollSample(phase: .began, deltaX: 0, deltaY: -5))
        _ = tracker.handle(NotchScrollSample(phase: .changed, deltaX: 1, deltaY: -10))
        #expect(tracker.total == CGSize(width: 1, height: -15))
        _ = tracker.handle(NotchScrollSample(phase: .ended, deltaX: 0, deltaY: 0))
        #expect(tracker.total == .zero)
    }

    @Test
    func pullNeverReachesItsDimension() {
        for distance in stride(from: CGFloat(1), through: 10_000, by: 97) {
            let pull = IslandRubberBand.pull(forDrag: distance, isOpened: false)
            #expect(pull > 0 && pull < 60)
        }
        // Dragging an opened island down still rubber-bands (dimension 70).
        #expect(IslandRubberBand.pull(forDrag: 10_000, isOpened: true) < 70)
        #expect(!IslandRubberBand.isPastThreshold(IslandRubberBand.pull(forDrag: 10_000, isOpened: true), isOpened: true))
    }

    @Test
    func thresholdsAreInclusive() {
        #expect(IslandRubberBand.isPastThreshold(IslandRubberBand.openThreshold, isOpened: false))
        #expect(!IslandRubberBand.isPastThreshold(IslandRubberBand.openThreshold - 0.01, isOpened: false))
        #expect(IslandRubberBand.isPastThreshold(IslandRubberBand.closeThreshold, isOpened: true))
        #expect(!IslandRubberBand.isPastThreshold(IslandRubberBand.closeThreshold + 0.01, isOpened: true))
        #expect(IslandRubberBand.offset(10, dimension: 0) == 0)
    }
}
