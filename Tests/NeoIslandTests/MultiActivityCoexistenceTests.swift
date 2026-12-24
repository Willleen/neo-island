import Foundation
import Testing
@testable import NeoIsland

@MainActor
struct MultiActivityCoexistenceTests {
    private let playingTrack = NowPlayingInfo(
        source: .system,
        title: "Track One",
        artist: "Artist",
        isPlaying: true,
        elapsedSampledAt: .now
    )

    @Test
    func timerInterruptsAndCancellingRestoresPlayingMusic() {
        let state = makeIslandState()
        let now = Date()

        state.nowPlaying.applyDebugTrack(playingTrack, at: now)
        #expect(state.islandClosedActivity()?.kind == .nowPlaying)
        #expect(!state.isIslandTuckedAway)

        // Start timer: takes over closed island without opening it.
        state.countdown.apply(.started(duration: 180, at: now), at: now)
        #expect(state.islandClosedActivity()?.kind == .timer)
        #expect(state.islandClosedActivity()?.symbolName == "timer")
        #expect(state.notchStatus == .closed)

        // Pause and resume timer.
        let paused = CountdownTimerState.started(duration: 180, at: now).paused(at: now + 30)
        state.countdown.apply(paused, at: now + 30)
        #expect(state.islandClosedActivity()?.symbolName == "pause.fill")

        let resumed = paused.resumed(at: now + 45)
        state.countdown.apply(resumed, at: now + 45)
        #expect(state.islandClosedActivity()?.symbolName == "timer")

        // Cancel timer: playing music seamlessly returns.
        state.countdown.apply(nil, at: now + 50)
        #expect(state.islandClosedActivity()?.kind == .nowPlaying)
        #expect(state.islandClosedActivity()?.content == .equalizer(isPlaying: true))
        #expect(!state.isIslandTuckedAway)
    }

    @Test
    func finishedTimerShowsDoneBrieflyWithoutPoppingThenRestoresMusic() {
        let state = makeIslandState()
        let now = Date()

        state.nowPlaying.applyDebugTrack(playingTrack, at: now)
        state.countdown.apply(.started(duration: 60, at: now), at: now)

        // Timer finishes: brief "Done", no duplicate pop or auto-open over Clock.
        state.countdown.apply(nil, at: now + 60.2)
        #expect(state.notchStatus == .closed)
        #expect(state.islandClosedActivity()?.kind == .timer)
        #expect(state.islandClosedActivity()?.content == .text(TimerStrings.finished))

        // After alertDuration (<= 2s), music reclaims the closed island.
        state.countdown.apply(nil, at: now + 60 + CountdownTimerController.alertDuration + 0.1)
        #expect(state.islandClosedActivity()?.kind == .nowPlaying)
    }

    @Test
    func fullPriorityStackUnwindsCleanlyBackToIdle() {
        let now = Date(timeIntervalSinceReferenceDate: 2_000_000)
        var events: [CalendarEventSummary] = [
            CalendarEventSummary(id: "m1", title: "Private 1:1", start: now + 8 * 60, end: now + 38 * 60),
        ]
        let defaults = isolatedDefaults()
        let calendar = CalendarActivityController(defaults: defaults) { _, _ in events }
        let state = IslandState(
            preferences: IslandPreferences(defaults: defaults),
            fullscreenHiding: FullscreenHidingController(defaults: defaults) { _ in false },
            nowPlaying: NowPlayingController(defaults: defaults),
            countdown: CountdownTimerController(defaults: defaults),
            calendar: calendar,
            shelf: ShelfStore(defaults: defaults)
        )
        defer { calendar.stop() }

        // Music -> Calendar -> Timer -> Transient
        state.nowPlaying.applyDebugTrack(playingTrack, at: now)
        #expect(state.islandClosedActivity()?.kind == .nowPlaying)

        calendar.isEnabled = true
        calendar.refresh(at: now)
        #expect(state.islandClosedActivity()?.kind == .calendar)

        state.countdown.apply(.started(duration: 120, at: now), at: now)
        #expect(state.islandClosedActivity()?.kind == .timer)

        let notice = IslandCompactActivity(
            kind: .notice, symbolName: "checkmark", tint: IslandActivityPalette.notice, content: .text("OK")
        )
        state.transientActivities.show(notice, duration: 1.0)
        #expect(state.islandClosedActivity()?.kind == .notice)

        // Unwind: Transient -> Timer -> Calendar -> Music -> Idle
        state.transientActivities.dismiss()
        #expect(state.islandClosedActivity()?.kind == .timer)

        state.countdown.apply(nil, at: now + 10)
        #expect(state.islandClosedActivity()?.kind == .calendar)

        events.removeAll()
        calendar.refresh(at: now + 10)
        #expect(state.islandClosedActivity()?.kind == .nowPlaying)

        let paused = NowPlayingInfo(source: .system, title: "Track One", isPlaying: false, elapsedSampledAt: now)
        state.nowPlaying.applyDebugTrack(paused, at: Date().addingTimeInterval(-180))
        #expect(state.islandClosedActivity() == nil)
        #expect(state.isIslandTuckedAway)
    }

    @Test
    func backgroundEventsDoNotInterruptOpenedWidgetsOrActivityPage() {
        let now = Date()
        let defaults = isolatedDefaults()
        var events: [CalendarEventSummary] = []
        let calendar = CalendarActivityController(defaults: defaults) { _, _ in events }
        let state = IslandState(
            preferences: IslandPreferences(defaults: defaults),
            fullscreenHiding: FullscreenHidingController(defaults: defaults) { _ in false },
            nowPlaying: NowPlayingController(defaults: defaults),
            countdown: CountdownTimerController(defaults: defaults),
            calendar: calendar,
            shelf: ShelfStore(defaults: defaults)
        )
        defer { calendar.stop() }
        state.shelf.isEnabled = true
        calendar.isEnabled = true

        // 1. User opens island on Widgets (e.g., managing shelf).
        state.notchOpen(reason: .click)
        state.page = .widgets

        state.nowPlaying.applyDebugTrack(playingTrack, at: now)
        let nextTrack = NowPlayingInfo(source: .system, title: "Track Two", isPlaying: true, elapsedSampledAt: now + 1)
        state.nowPlaying.applyDebugTrack(nextTrack, at: now + 1)
        state.countdown.apply(.started(duration: 60, at: now), at: now)
        state.countdown.apply(nil, at: now + 60.5)
        events = [CalendarEventSummary(id: "e1", title: "Standup", start: now + 5 * 60, end: now + 35 * 60)]
        calendar.refresh(at: now)
        state.transientActivities.show(
            IslandCompactActivity(kind: .notice, symbolName: "checkmark", tint: .white, content: .text("Done")),
            duration: 1.0
        )
        state.transientActivities.dismiss()

        #expect(state.notchStatus == .opened)
        #expect(state.page == .widgets)
        #expect(state.notchOpenReason == .click)

        // 2. User switches to Activity page viewing music; background events must not switch page.
        state.page = .activity
        state.nowPlaying.applyDebugTrack(
            NowPlayingInfo(source: .system, title: "Track Three", isPlaying: true, elapsedSampledAt: now + 2),
            at: now + 2
        )
        calendar.refresh(at: now + 60)
        #expect(state.notchStatus == .opened)
        #expect(state.page == .activity)
        #expect(state.showsMusicHero)
    }

    @Test
    func backgroundEventsStayHiddenInFullscreenAndRevealOnReturn() {
        let fullscreen = FakeFullscreen()
        let state = makeIslandState(fullscreen: fullscreen)
        let now = Date()

        fullscreen.isFullscreen = true
        state.fullscreenHiding.refresh()
        #expect(state.fullscreenHiding.hidesIsland)
        #expect(state.isIslandTuckedAway)

        state.nowPlaying.applyDebugTrack(playingTrack, at: now)
        state.countdown.apply(.started(duration: 60, at: now), at: now)
        state.countdown.apply(nil, at: now + 60.2)
        state.transientActivities.show(
            IslandCompactActivity(kind: .notice, symbolName: "checkmark", tint: .white, content: .text("Hi")),
            duration: 1.0
        )

        #expect(state.notchStatus == .closed)
        #expect(state.isIslandTuckedAway)

        fullscreen.isFullscreen = false
        state.fullscreenHiding.refresh()
        #expect(!state.fullscreenHiding.hidesIsland)
        #expect(!state.isIslandTuckedAway)
        #expect(state.notchStatus == .closed)
        state.transientActivities.dismiss()
    }

    @Test
    func fileDragOpensCancelsAndShelvesCleanly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("report.pdf")
        try Data("pdf".utf8).write(to: file)

        let state = makeIslandState()
        state.shelf.isEnabled = true

        // Dragging over closed island opens it in hover mode with drop targets.
        state.beginFileDrag()
        #expect(state.notchStatus == .opened)
        #expect(state.notchOpenReason == .hover)
        #expect(state.isFileDragActive)

        // Cancelling the drag clears drop mode; moving outside closes hover-opened island.
        state.endFileDrag()
        #expect(!state.isFileDragActive)
        let panel = IslandPanelController(state: state)
        panel.handleMouseMoved(NSPoint(x: 9999, y: 9999))
        #expect(state.notchStatus == .closed)

        // Dropping onto shelf parks file and switches to widgets page.
        state.beginFileDrag()
        state.shelveDroppedFiles([file])
        #expect(!state.isFileDragActive)
        #expect(state.page == .widgets)
        #expect(state.shelf.items.count == 1)
        #expect(state.shelf.items.first?.displayName == "report.pdf")
    }
}
