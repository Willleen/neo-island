// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/IslandInteraction.swift (the
// UserDefaults-backed settings of IslandInteractionController; hidesWhenIdle,
// pointer / pull / page state left out) — GPL-3.0, see LICENSE.

import Foundation
import Observation

/// How the island reacts to the pointer and the trackpad, persisted in
/// `UserDefaults`. The full-screen flag lives on `FullscreenHidingController`
/// (same `interaction.` key family) and launch at login on
/// `LaunchAtLoginService` (the system is the source of truth there).
@MainActor
@Observable
final class IslandPreferences {
    static let hoverOpensDefaultsKey = "interaction.hoverOpens"
    static let swipeGesturesDefaultsKey = "interaction.swipeGestures"
    static let pullStrengthDefaultsKey = "interaction.pullStrength"
    static let pullStrengthRange: ClosedRange<Double> = 0...2
    static let defaultPullStrength: Double = 0.55

    /// Off by default: hovering only highlights the island.
    var hoverOpens: Bool {
        didSet {
            guard hoverOpens != oldValue else { return }
            defaults.set(hoverOpens, forKey: Self.hoverOpensDefaultsKey)
        }
    }

    /// Two-finger swipes on the notch / island (open, hide, reveal).
    var swipeGesturesEnabled: Bool {
        didSet {
            guard swipeGesturesEnabled != oldValue else { return }
            defaults.set(swipeGesturesEnabled, forKey: Self.swipeGesturesDefaultsKey)
        }
    }

    /// How much the island stretches under a drag or swipe: 0 keeps it
    /// rigid, 0.55 (the default) is a subtle rubber band, 2 is extra stretchy. Only the
    /// look changes; how far you drag to open or close stays the same.
    var pullStrength: Double {
        didSet {
            let clamped = min(Self.pullStrengthRange.upperBound, max(Self.pullStrengthRange.lowerBound, pullStrength))
            if clamped != pullStrength { pullStrength = clamped; return }
            guard pullStrength != oldValue else { return }
            defaults.set(pullStrength, forKey: Self.pullStrengthDefaultsKey)
        }
    }

    @ObservationIgnored
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Self.hoverOpensDefaultsKey: false,
            Self.swipeGesturesDefaultsKey: true,
            Self.pullStrengthDefaultsKey: Self.defaultPullStrength,
        ])
        self.hoverOpens = defaults.bool(forKey: Self.hoverOpensDefaultsKey)
        self.swipeGesturesEnabled = defaults.bool(forKey: Self.swipeGesturesDefaultsKey)
        self.pullStrength = min(
            Self.pullStrengthRange.upperBound,
            max(Self.pullStrengthRange.lowerBound, defaults.double(forKey: Self.pullStrengthDefaultsKey))
        )
    }
}
