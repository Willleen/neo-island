// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/SystemActivityTests.swift (CalendarEventSummaryTests,
// ShelfStoreTests) — GPL-3.0, see LICENSE. Battery and Bluetooth tests are
// left out (neo-island has neither monitor); the transient-priority tests
// live in IslandActivityResolverTests.swift.

import EventKit
import Foundation
import Testing
@testable import NeoIsland

struct CalendarEventSummaryTests {
    @Test
    @MainActor
    func meetingLinksAreRecognizedWithoutOpeningUnrelatedURLs() {
        let event = EKEvent(eventStore: EKEventStore())
        event.url = URL(string: "https://example.com/course")
        event.notes = "Lecture at https://meet.google.com/abc-defg-hij"
        #expect(CalendarActivityController.meetingURL(in: event)?.host == "meet.google.com")
        event.notes = "https://zoom.us.example.com/j/123"
        #expect(CalendarActivityController.meetingURL(in: event) == nil)
    }

    @Test
    func reportsMinutesUntilStart() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let event = CalendarEventSummary(id: "1", title: "Standup", start: now + 4 * 60 + 10, end: now + 3600)
        #expect(event.minutesUntilStart(at: now) == 5)
        #expect(event.isUpcoming(at: now, within: 15 * 60))
        #expect(!event.isUpcoming(at: now + 300, within: 15 * 60))
    }

    @Test
    @MainActor
    func handlesRescheduleCancellationBackToBackAndHidesTitleWhenClosed() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        var feed: [CalendarEventSummary] = [
            // In-progress meeting A (10:00–10:30) and back-to-back B (10:30–11:00)
            CalendarEventSummary(id: "a", title: "Confidential Review", start: now - 15 * 60, end: now + 15 * 60),
            CalendarEventSummary(id: "b", title: "Secret Board Sync", start: now + 10 * 60, end: now + 40 * 60),
            // Already ended meeting should be dropped.
            CalendarEventSummary(id: "past", title: "Old Sync", start: now - 60 * 60, end: now - 1),
        ]

        let defaults = isolatedDefaults()
        let calendar = CalendarActivityController(defaults: defaults) { _, _ in feed }
        let state = IslandState(
            preferences: IslandPreferences(defaults: defaults),
            fullscreenHiding: FullscreenHidingController(defaults: defaults) { _ in false },
            nowPlaying: NowPlayingController(defaults: defaults),
            countdown: CountdownTimerController(defaults: defaults),
            calendar: calendar,
            shelf: ShelfStore(defaults: defaults)
        )
        defer { calendar.stop() }

        calendar.isEnabled = true
        calendar.refresh(at: now)
        #expect(calendar.upcoming.map(\.id) == ["a", "b"])
        #expect(calendar.soonEvent(at: now)?.id == "b")

        // Closed pill must never expose meeting title.
        let closed = state.upcomingEventActivity()
        #expect(closed?.kind == .calendar)
        #expect(closed?.content == .text("in 10m"))
        if case .text(let label) = closed?.content {
            #expect(!label.contains("Secret"))
            #expect(!label.contains("Confidential"))
        }

        // Reschedule B out of the 15-minute window: closed island yields.
        feed[1].start = now + 45 * 60
        feed[1].end = now + 75 * 60
        calendar.refresh(at: now)
        #expect(state.upcomingEventActivity() == nil)

        // Move B back in, then cancel it: closed island yields and tile drops it.
        feed[1].start = now + 5 * 60
        feed[1].end = now + 35 * 60
        calendar.refresh(at: now)
        #expect(state.upcomingEventActivity()?.content == .text("in 5m"))

        feed.removeAll { $0.id == "b" }
        calendar.refresh(at: now)
        #expect(state.upcomingEventActivity() == nil)
        #expect(calendar.upcoming.map(\.id) == ["a"])

        // Back-to-back handoff: A ends and C starts in 8 minutes.
        let later = now + 20 * 60
        feed.append(CalendarEventSummary(id: "c", title: "1:1 Catchup", start: later + 8 * 60, end: later + 38 * 60))
        calendar.refresh(at: later)
        #expect(calendar.upcoming.map(\.id) == ["c"])
        #expect(state.upcomingEventActivity()?.content == .text("in 8m"))
    }
}

struct ShelfQuickLookTests {
    @Test
    @MainActor
    func previewSelectionSkipsMissingFilesAndMapsTargetIndex() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileA = dir.appendingPathComponent("a.txt")
        let missing = dir.appendingPathComponent("missing.txt")
        let fileB = dir.appendingPathComponent("b.png")
        try Data("a".utf8).write(to: fileA)
        try Data("b".utf8).write(to: fileB)

        let selection = try #require(
            ShelfQuickLookController.previewSelection(for: fileB, in: [fileA, missing, fileB, fileA])
        )
        #expect(selection.items.map(\.lastPathComponent) == ["a.txt", "b.png"])
        #expect(selection.index == 1)

        // Missing target refuses preview.
        #expect(ShelfQuickLookController.previewSelection(for: missing, in: [fileA, missing]) == nil)

        // Standalone existing target not in candidates still previews at index 0.
        let standalone = try #require(
            ShelfQuickLookController.previewSelection(for: fileB, in: [fileA])
        )
        #expect(standalone.items.map(\.lastPathComponent) == ["b.png", "a.txt"])
        #expect(standalone.index == 0)

        // DataSource mirrors updated items and ignores missing paths.
        let controller = ShelfQuickLookController()
        controller.updateItems([fileA, missing, fileB])
        #expect(controller.items.map(\.lastPathComponent) == ["a.txt", "b.png"])
        #expect(controller.currentURL?.lastPathComponent == "a.txt")
    }
}

struct ShelfStoreTests {
    @Test(arguments: [false, true])
    @MainActor
    func renamedAndUnavailableFilesSurviveReload(addedAgain: Bool) throws {
        let defaults = UserDefaults(suiteName: "ShelfStoreTests.\(UUID())")!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let src = directory.appendingPathComponent("first.txt")
        let dest = directory.appendingPathComponent("renamed.txt")
        try Data().write(to: src)
        let store = ShelfStore(defaults: defaults)
        store.add([src])
        var item = try #require(store.items.first)
        try FileManager.default.moveItem(at: src, to: dest)
        if addedAgain {
            store.add([dest])
            #expect(store.items.count == 1)
            item = try #require(store.items.first)
        }
        #expect(store.availableURLs(for: [item]).first?.lastPathComponent == "renamed.txt")
        try FileManager.default.removeItem(at: dest)
        let restored = ShelfStore(defaults: defaults)
        #expect(restored.items.first?.id == item.id)
        #expect(restored.unavailable.contains(item.id))
        #expect(restored.availableURLs(for: [item]).isEmpty)
    }

    @Test
    @MainActor
    func addsDedupesAndRemoves() throws {
        let defaults = UserDefaults(suiteName: "ShelfStoreTests.\(UUID().uuidString)")!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("note.txt")
        try Data("hi".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ShelfStore(defaults: defaults)
        #expect(!store.isEnabled)
        store.add([file, file])
        #expect(store.items.count == 1)
        #expect(store.items.first?.displayName == "note.txt")

        let reloaded = ShelfStore(defaults: defaults)
        #expect(reloaded.items.count == 1)

        store.remove(store.items[0])
        #expect(store.items.isEmpty)
    }
}
