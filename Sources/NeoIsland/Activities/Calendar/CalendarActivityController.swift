// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/CalendarActivity.swift — GPL-3.0, see
// LICENSE.

import AppKit
import EventKit
import Foundation
import Observation

/// One upcoming calendar event, copied out of EventKit.
struct CalendarEventSummary: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var meetingURL: URL? = nil
    var calendarID: String? = nil
    var externalID: String? = nil

    /// Whole minutes until the event starts, rounded up (0 once started).
    func minutesUntilStart(at now: Date) -> Int {
        max(0, Int((start.timeIntervalSince(now) / 60).rounded(.up)))
    }

    func isUpcoming(at now: Date, within window: TimeInterval) -> Bool {
        start > now && start.timeIntervalSince(now) <= window
    }
}

/// Upcoming events for the island. Off by default: enabling it asks for
/// full calendar access (`NSCalendarsFullAccessUsageDescription`).
@MainActor
@Observable
final class CalendarActivityController {
    static let enabledDefaultsKey = "activity.calendar.enabled"
    /// An event starting within this window takes over the closed island.
    static let soonWindow: TimeInterval = 15 * 60
    static let lookahead: TimeInterval = 24 * 60 * 60
    static let refreshInterval: TimeInterval = 60

    enum Access: Equatable {
        case unknown
        case granted
        case denied
    }

    private(set) var upcoming: [CalendarEventSummary] = []
    private(set) var access: Access = .unknown
    /// Bumped on every refresh so "starts in N min" labels re-render.
    private(set) var lastRefresh = Date()

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled { start() } else { stop() }
        }
    }

    /// Next event starting within `soonWindow`, if any.
    func soonEvent(at now: Date = Date()) -> CalendarEventSummary? {
        upcoming.first { $0.isUpcoming(at: now, within: Self.soonWindow) }
    }

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let store = EKEventStore()
    @ObservationIgnored
    private let eventProvider: ((Date, Date) -> [CalendarEventSummary])?
    @ObservationIgnored
    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored
    private var changeObserver: NSObjectProtocol?

    init(
        defaults: UserDefaults = .standard,
        eventProvider: ((Date, Date) -> [CalendarEventSummary])? = nil
    ) {
        self.defaults = defaults
        self.eventProvider = eventProvider
        defaults.register(defaults: [Self.enabledDefaultsKey: false])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
    }

    /// Normalizes a raw event batch: drops ended events, orders
    /// deterministically across concurrent or back-to-back meetings, and
    /// caps the list for the tile.
    nonisolated static func normalizeUpcoming(
        _ raw: [CalendarEventSummary],
        at now: Date,
        limit: Int = 5
    ) -> [CalendarEventSummary] {
        Array(
            raw
                .filter { $0.end > now }
                .sorted { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.id < rhs.id
                }
                .prefix(limit)
        )
    }

    func start() {
        guard isEnabled, refreshTask == nil else { return }
        if eventProvider != nil {
            handleAccess(granted: true)
            return
        }
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.handleAccess(granted: granted)
                }
            }
        }
    }

    func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
        changeObserver = nil
        upcoming = []
    }

    private func handleAccess(granted: Bool) {
        access = granted ? .granted : .denied
        guard granted, isEnabled, refreshTask == nil else { return }

        if eventProvider == nil {
            changeObserver = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged,
                object: store,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refresh()
                }
            }
        }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: .seconds(Self.refreshInterval))
            }
        }
    }

    func open(_ event: CalendarEventSummary) {
        if let url = event.meetingURL {
            NSWorkspace.shared.open(url)
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
            guard let calendarID = event.calendarID, let externalID = event.externalID else { return }
            // Use Calendar's documented scripting commands. Identifiers are
            // arguments, never executable script text. Opening Calendar above
            // also works if Automation permission is denied.
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", Self.showEventScript, calendarID, externalID,
                                 String(Int(event.start.timeIntervalSinceNow))]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
    }

    private static let showEventScript = """
        on run argv
            set calendarKey to item 1 of argv
            set eventKey to item 2 of argv
            set targetDate to (current date) + (item 3 of argv as integer)
            tell application id "com.apple.iCal"
                view calendar at targetDate
                try
                    show (first event of calendar id calendarKey whose uid is eventKey)
                end try
            end tell
        end run
        """

    static func meetingURL(in event: EKEvent) -> URL? {
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        let range = NSRange(text.startIndex..., in: text)
        return linkDetector?.matches(in: text, range: range).compactMap(\.url).first { url in
            guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
            return (host == "meet.google.com" && url.path.count > 1)
                || ((host == "zoom.us" || host.hasSuffix(".zoom.us")) && (url.path.hasPrefix("/j/") || url.path.hasPrefix("/my/")))
                || ((host == "teams.microsoft.com" || host == "teams.live.com") && (url.path.hasPrefix("/l/meetup-join/") || url.path.hasPrefix("/meet/")))
        }
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    func refresh(at now: Date = Date()) {
        guard access == .granted else { return }
        let end = now.addingTimeInterval(Self.lookahead)
        let raw: [CalendarEventSummary]
        if let eventProvider {
            raw = eventProvider(now, end)
        } else {
            let predicate = store.predicateForEvents(
                withStart: now,
                end: end,
                calendars: nil
            )
            raw = store.events(matching: predicate)
                .filter { !$0.isAllDay && $0.status != .canceled && $0.endDate > now }
                .map { event in
                    CalendarEventSummary(
                        id: event.eventIdentifier ?? UUID().uuidString,
                        title: event.title ?? "",
                        start: event.startDate,
                        end: event.endDate,
                        meetingURL: Self.meetingURL(in: event),
                        calendarID: event.calendar?.calendarIdentifier,
                        externalID: event.calendarItemExternalIdentifier
                    )
                }
        }
        applyEvents(raw, at: now)
    }

    func applyEvents(_ raw: [CalendarEventSummary], at now: Date = Date()) {
        let next = Self.normalizeUpcoming(raw, at: now)
        if next != upcoming {
            upcoming = next
        }
        lastRefresh = now
    }
}
