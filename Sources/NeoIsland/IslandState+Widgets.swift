// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/AppModel+Activities.swift (beginFileDrag,
// endFileDrag, airDropFiles, shelveDroppedFiles, upcomingEventActivity,
// showsCalendarCard, showsTimerCard, handleCountdownFinished) — GPL-3.0,
// see LICENSE.

import AppKit
import Foundation

/// Timer, calendar and file shelf glue: what they show and the file-drag
/// flow onto the island.
extension IslandState {
    // MARK: - File drag → AirDrop / shelf

    /// A file drag reached the island: open it (without stealing focus
    /// from the app the drag came from) and show the drop targets.
    func beginFileDrag() {
        guard !isFileDragActive else { return }
        pagePreview = nil
        isFileDragActive = true
        isManuallyHidden = false
        if notchStatus != .opened {
            notchOpen(reason: .hover)
        }
    }

    /// The drag ended. Dropped or not, the targets go away; the island
    /// then closes on its own once the pointer leaves it.
    func endFileDrag() {
        isFileDragActive = false
    }

    /// Sends files with AirDrop. macOS has no public API to list nearby
    /// devices, so this opens the system AirDrop picker to choose one.
    func airDropFiles(_ urls: [URL]) {
        isFileDragActive = false
        guard !urls.isEmpty,
              let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: urls)
        notchClose()
    }

    func airDropPayload(_ payload: ShelfDropPayload) {
        var urls = payload.fileURLs
        if !payload.imageDatas.isEmpty {
            let staged = shelf.addStagedImages(payload.imageDatas)
            urls.append(contentsOf: staged.map(\.url))
        }
        airDropFiles(urls)
    }

    func shelveDroppedFiles(_ urls: [URL]) {
        shelveDroppedPayload(ShelfDropPayload(fileURLs: urls))
    }

    func shelveDroppedPayload(_ payload: ShelfDropPayload) {
        isFileDragActive = false
        guard !payload.isEmpty else { return }
        shelf.add(payload: payload)
        shelfTab = .files
        pagePreview = nil
        page = .widgets
    }

    var showsShelfArea: Bool {
        shelf.isEnabled || clipboard.isEnabled
    }

    var activeShelfTab: ShelfTab {
        if shelf.isEnabled && clipboard.isEnabled {
            return shelfTab
        }
        return clipboard.isEnabled ? .clipboard : .files
    }

    // MARK: - Calendar and timer

    /// "In 5 min" on the closed island when an event starts soon.
    func upcomingEventActivity() -> IslandCompactActivity? {
        guard calendar.isEnabled else { return nil }
        let now = calendar.lastRefresh
        guard let event = calendar.soonEvent(at: now) else { return nil }
        return IslandCompactActivity(
            kind: .calendar,
            symbolName: "calendar",
            tint: IslandActivityPalette.calendar,
            content: .text("in \(event.minutesUntilStart(at: now))m")
        )
    }

    var showsCalendarCard: Bool {
        calendar.isEnabled && calendar.access == .granted && !calendar.upcoming.isEmpty
    }

    /// The Clock app's timer card, only while a timer is running/paused/done.
    var showsTimerCard: Bool {
        countdown.isEnabled && countdown.state != nil
    }

    /// The Clock app plays its own alarm and banner, so do not pop or open
    /// the island on finish; the brief "Done" indicator clears on its own.
    func handleCountdownFinished() {
        // Intentionally passive to avoid duplicating Clock's system alert.
    }
}
