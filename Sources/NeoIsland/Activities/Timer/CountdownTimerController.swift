// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/CountdownTimer.swift
// (CountdownTimerController) — GPL-3.0, see LICENSE. The persisted
// on/off switch (AppModel.timerActivityEnabled upstream) lives here as
// `isEnabled`.

import AppKit
import Foundation
import Observation

/// Mirrors the macOS Clock app's timer on the island. Read-only: pausing or
/// cancelling happens in the Clock app (button on the card opens it).
@MainActor
@Observable
final class CountdownTimerController {
    static let pollInterval: Duration = .seconds(1)
    /// How long "Done" stays on the island after a timer runs out (≤ 2 s so
    /// it confirms completion without competing with Clock's own alarm).
    static let alertDuration: TimeInterval = 2
    static let clockBundleIdentifier = "com.apple.clock"

    static let enabledDefaultsKey = "activity.timer.enabled"

    private(set) var state: CountdownTimerState?

    /// Settings -> Activities -> Timer. Off stops mirroring the countdown
    /// from the Clock app.
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled { start() } else { stop() }
        }
    }

    var isAlerting: Bool { state?.phase == .finished }

    /// Called once each time a mirrored timer reaches zero.
    @ObservationIgnored
    var onFinish: (() -> Void)?

    /// Called when a timer appears or goes away (the panel height depends on it).
    @ObservationIgnored
    var onPresenceChange: (() -> Void)?

    @ObservationIgnored
    private let readSystemTimer: @Sendable () async -> SystemClockTimer?
    @ObservationIgnored
    private var pollTask: Task<Void, Never>?
    @ObservationIgnored
    private var finishedAt: Date?
    @ObservationIgnored
    private let defaults: UserDefaults

    init(
        defaults: UserDefaults = .standard,
        readSystemTimer: @escaping @Sendable () async -> SystemClockTimer? = CountdownTimerController.readClockPreferences
    ) {
        self.defaults = defaults
        self.readSystemTimer = readSystemTimer
        defaults.register(defaults: [Self.enabledDefaultsKey: true])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
    }

    func start() {
        guard isEnabled, pollTask == nil else { return }
        pollTask = Task(priority: .utility) { [weak self, readSystemTimer] in
            while !Task.isCancelled {
                let timer = await readSystemTimer()
                guard !Task.isCancelled, self != nil else { return }
                let time = Date.now
                self?.apply(timer?.countdownState(at: time), at: time)
                try? await Task.sleep(for: Self.pollInterval, tolerance: .milliseconds(50))
            }
        }
    }

    @concurrent
    private static func readClockPreferences() async -> SystemClockTimer? {
        let domain = SystemClockTimerParser.domain as CFString
        CFPreferencesAppSynchronize(domain)
        guard let preferences = CFPreferencesCopyMultiple(nil, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
                as? [String: Any] else {
            return nil
        }
        return SystemClockTimerParser.activeTimer(in: preferences)
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        finishedAt = nil
        if state != nil {
            state = nil
            onPresenceChange?()
        }
    }

    /// Clears the "Done" state early.
    func acknowledge() {
        guard isAlerting else { return }
        // Keep finishedAt so the next poll doesn't bring "Done" back.
        finishedAt = .distantPast
        state = nil
        onPresenceChange?()
    }

    func openClockApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.clockBundleIdentifier) else {
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Folds a freshly read system state into the mirrored one. A timer
    /// that just ran out shows "Done" for `alertDuration`, whether the
    /// Clock app still reports it running or has already reset it.
    func apply(_ system: CountdownTimerState?, at time: Date) {
        let previous = state
        var next = system?.finishedIfDue(at: time)

        if next?.phase == .finished {
            finishedAt = finishedAt ?? next?.finishedAt ?? time
        } else if next == nil, previous?.phase == .running,
                  let end = previous?.endDate, end.timeIntervalSince(time) < 2 {
            // Clock reset the timer as it fired.
            finishedAt = finishedAt ?? end
        } else if next != nil {
            finishedAt = nil
        }

        if next == nil || next?.phase == .finished, let finishedAt {
            if time.timeIntervalSince(finishedAt) < Self.alertDuration {
                next = CountdownTimerState(
                    phase: .finished,
                    totalDuration: previous?.totalDuration ?? next?.totalDuration ?? 0,
                    endDate: nil,
                    pausedRemaining: nil,
                    finishedAt: finishedAt
                )
            } else {
                next = nil
            }
        }

        guard next != state else { return }
        state = next
        if (previous == nil) != (next == nil) {
            onPresenceChange?()
        }
        if next?.phase == .finished, previous?.phase != .finished {
            onFinish?()
        }
    }
}
