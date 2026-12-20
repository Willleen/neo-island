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
