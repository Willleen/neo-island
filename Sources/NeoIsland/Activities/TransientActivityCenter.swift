// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/TransientActivityCenter.swift — GPL-3.0, see LICENSE.

import Foundation
import Observation

/// Short-lived feedback that briefly occupies the closed island (≤ 2 s) and
/// then restores whatever persistent activity was showing underneath.
/// Rapid triggers replace the current notice and reset its timer so repeated
/// feedback of the same kind merges cleanly.
@MainActor
@Observable
final class IslandTransientActivityCenter {
    nonisolated static let maximumDuration: TimeInterval = 2.0
    nonisolated static let defaultDuration: TimeInterval = 1.8

    private(set) var current: IslandCompactActivity?

    @ObservationIgnored
    private var clearTask: Task<Void, Never>?

    nonisolated static func clampedDuration(_ duration: TimeInterval) -> TimeInterval {
        min(maximumDuration, max(0.1, duration))
    }

    /// Shows `activity` for at most `maximumDuration`, replacing any active
    /// transient notice and resetting its dismissal timer.
    func show(_ activity: IslandCompactActivity, duration: TimeInterval = defaultDuration) {
        let resolved = Self.clampedDuration(duration)
        current = activity
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int((resolved * 1000).rounded())))
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }

    func dismiss() {
        clearTask?.cancel()
        clearTask = nil
        current = nil
    }
}
