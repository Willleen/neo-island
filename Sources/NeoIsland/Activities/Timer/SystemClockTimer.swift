// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/CountdownTimer.swift (SystemClockTimer,
// SystemClockTimerParser) — GPL-3.0, see LICENSE.

import Foundation

/// One timer from the macOS Clock app, read from `mobiletimerd`'s
/// preferences (`com.apple.mobiletimerd`). There is no public API; the
/// layout was checked on macOS 27:
/// - `MTTimerState` 1 = idle, 2 = paused, 3 = running
/// - `MTTimerFireTime` holds the end `Date` while running, or the
///   remaining seconds (a number) while paused
/// - `MTTimerDuration` is the total length
struct SystemClockTimer: Equatable, Sendable {
    enum State: Int, Sendable {
        case idle = 1
        case paused = 2
        case running = 3
    }

    var state: State
    var duration: TimeInterval?
    var fireDate: Date?
    var remaining: TimeInterval?

    /// The island's countdown value for this timer, nil when idle.
    func countdownState(at now: Date) -> CountdownTimerState? {
        switch state {
        case .running:
            guard let fireDate else { return nil }
            let left = max(0, fireDate.timeIntervalSince(now))
            return CountdownTimerState(
                phase: .running,
                totalDuration: max(duration ?? left, left, 1),
                endDate: fireDate,
                pausedRemaining: nil,
                finishedAt: nil
            )
        case .paused:
            guard let remaining else { return nil }
            return CountdownTimerState(
                phase: .paused,
                totalDuration: max(duration ?? remaining, remaining, 1),
                endDate: nil,
                pausedRemaining: remaining,
                finishedAt: nil
            )
        case .idle:
            return nil
        }
    }
}

enum SystemClockTimerParser {
    static let domain = "com.apple.mobiletimerd"

    /// Every timer found anywhere in the preferences tree.
    static func timers(in value: Any) -> [SystemClockTimer] {
        var result: [SystemClockTimer] = []
        collect(value, into: &result, depth: 0)
        return result
    }

    /// The timer the island should mirror: the running one that ends first,
    /// else a paused one.
    static func activeTimer(in value: Any) -> SystemClockTimer? {
        let all = timers(in: value)
        let running = all
            .filter { $0.state == .running && $0.fireDate != nil }
            .min { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
        return running ?? all.first { $0.state == .paused && $0.remaining != nil }
    }

    private static func collect(_ value: Any, into result: inout [SystemClockTimer], depth: Int) {
        guard depth < 12 else { return }
        if let dictionary = value as? [String: Any] {
            if let timer = timer(from: dictionary) {
                result.append(timer)
                return
            }
            for child in dictionary.values {
                collect(child, into: &result, depth: depth + 1)
            }
        } else if let array = value as? [Any] {
            for child in array {
                collect(child, into: &result, depth: depth + 1)
            }
        }
    }

    static func timer(from dictionary: [String: Any]) -> SystemClockTimer? {
        guard let rawState = (dictionary["MTTimerState"] as? NSNumber)?.intValue,
              let state = SystemClockTimer.State(rawValue: rawState) else { return nil }
        let fireTime = dictionary["MTTimerFireTime"]
        return SystemClockTimer(
            state: state,
            duration: dictionary["MTTimerDuration"].flatMap(firstNumber),
            fireDate: fireTime.flatMap(firstDate),
            remaining: state == .paused ? fireTime.flatMap(firstNumber) : nil
        )
    }

    private static func firstDate(_ value: Any) -> Date? {
        if let date = value as? Date { return date }
        if let dictionary = value as? [String: Any] {
            for key in dictionary.keys.sorted() {
                if let date = dictionary[key].flatMap(firstDate) { return date }
            }
        }
        return nil
    }

    private static func firstNumber(_ value: Any) -> TimeInterval? {
        if value is Date { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        if let dictionary = value as? [String: Any] {
            for key in dictionary.keys.sorted() {
                if let number = dictionary[key].flatMap(firstNumber) { return number }
            }
        }
        return nil
    }
}
