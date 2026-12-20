// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/CountdownTimer.swift (CountdownTimerState)
// — GPL-3.0, see LICENSE.

import Foundation

/// Pure value describing one countdown. Wall-clock based (`endDate`) so the
/// remaining time stays correct across sleep/wake and app relaunches.
struct CountdownTimerState: Equatable, Codable, Sendable {
    enum Phase: String, Codable, Sendable {
        case running
        case paused
        case finished
    }

    var phase: Phase
    /// Total length of the countdown, including any `+1 min` extensions.
    var totalDuration: TimeInterval
    /// Set while `.running`.
    var endDate: Date?
    /// Set while `.paused`.
    var pausedRemaining: TimeInterval?
    /// Set once `.finished`.
    var finishedAt: Date?

    static func started(duration: TimeInterval, at now: Date) -> CountdownTimerState {
        let duration = max(1, duration)
        return CountdownTimerState(
            phase: .running,
            totalDuration: duration,
            endDate: now.addingTimeInterval(duration),
            pausedRemaining: nil,
            finishedAt: nil
        )
    }

    func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .running:
            return max(0, (endDate ?? now).timeIntervalSince(now))
        case .paused:
            return max(0, pausedRemaining ?? 0)
        case .finished:
            return 0
        }
    }

    /// Fraction of the countdown already elapsed, 0...1.
    func progress(at now: Date) -> Double {
        guard totalDuration > 0 else { return 1 }
        return min(1, max(0, 1 - remaining(at: now) / totalDuration))
    }

    func paused(at now: Date) -> CountdownTimerState {
        guard phase == .running else { return self }
        var next = self
        next.pausedRemaining = remaining(at: now)
        next.endDate = nil
        next.phase = .paused
        return next
    }

    func resumed(at now: Date) -> CountdownTimerState {
        guard phase == .paused else { return self }
        var next = self
        next.endDate = now.addingTimeInterval(pausedRemaining ?? 0)
        next.pausedRemaining = nil
        next.phase = .running
        return next
    }

    /// Adds time. A finished countdown restarts with just the added time.
    func extended(by seconds: TimeInterval, at now: Date) -> CountdownTimerState {
        var next = self
        switch phase {
        case .running:
            next.endDate = (endDate ?? now).addingTimeInterval(seconds)
            next.totalDuration += seconds
        case .paused:
            next.pausedRemaining = (pausedRemaining ?? 0) + seconds
            next.totalDuration += seconds
        case .finished:
            return .started(duration: seconds, at: now)
        }
        return next
    }

    /// Returns the finished state when a running countdown has reached zero,
    /// otherwise `self` unchanged.
    func finishedIfDue(at now: Date) -> CountdownTimerState {
        guard phase == .running, remaining(at: now) <= 0 else { return self }
        var next = self
        next.phase = .finished
        next.finishedAt = endDate ?? now
        next.endDate = nil
        next.pausedRemaining = nil
        return next
    }

    /// `mm:ss`, or `h:mm:ss` from one hour up. Rounds up so the display
    /// reads `00:01` until the very last moment, like the iPhone timer.
    static func format(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}

