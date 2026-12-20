// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/TransientActivityCenter.swift — GPL-3.0, see LICENSE.

import Foundation
import Observation

/// Short-lived activities that flash on the closed island and disappear on
/// their own, like the iPhone's charging, AirPods and volume indicators.
///
/// Modules (battery, Bluetooth, volume/brightness HUD, …) call `show` and
/// never need to know about the island's layout or priorities;
/// `IslandActivityResolver` decides when a transient activity wins.
@MainActor
@Observable
final class IslandTransientActivityCenter {
    static let defaultDuration: TimeInterval = 2.5

    private(set) var current: IslandCompactActivity?

    @ObservationIgnored
    private var clearTask: Task<Void, Never>?

    /// Shows `activity` for `duration`, replacing whatever transient
    /// activity was showing (rapid volume changes just update the value).
    func show(_ activity: IslandCompactActivity, duration: TimeInterval = defaultDuration) {
        current = activity
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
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
