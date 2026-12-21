// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/IslandInteraction.swift — GPL-3.0, see LICENSE.

import CoreGraphics

/// Pull that tracks the finger at first and resists more the further it
/// goes, like iOS overscroll. Never reaches `dimension`.
enum IslandRubberBand {
    /// Pulling the closed island down this far opens it on release.
    static let openThreshold: CGFloat = 64
    /// Pulling the opened island up this far closes it on release.
    static let closeThreshold: CGFloat = -45
    /// How far the opened island can be pushed up toward the notch.
    static let maxCollapsePull: CGFloat = 110

    /// Clamp the visual direction to 30° either side of straight down.
    /// Gesture classification still uses the original, unclamped travel.
    static func swipeSlope(for travel: CGSize) -> CGFloat? {
        guard travel.height > 0 else { return nil }
        let limit = 1 / CGFloat(3).squareRoot()
        return min(limit, max(-limit, travel.width / travel.height))
    }

    static func offset(_ distance: CGFloat, dimension: CGFloat) -> CGFloat {
        guard dimension > 0, distance != 0 else { return 0 }
        let magnitude = (1 - 1 / (abs(distance) * 0.55 / dimension + 1)) * dimension
        return distance < 0 ? -magnitude : magnitude
    }

    /// Pull for a drag of `distance` points (positive = down).
    /// The opened island follows an upward drag almost 1:1, so it feels
    /// like pushing it back into the notch.
    static func pull(forDrag distance: CGFloat, isOpened: Bool) -> CGFloat {
        if isOpened && distance < 0 {
            return max(-maxCollapsePull, distance * 0.8)
        }
        return offset(distance, dimension: isOpened ? 70 : 60)
    }

    /// Compare screen travel in points, independent of resistance and visual strength.
    static func isPastThreshold(_ travel: CGFloat, isOpened: Bool) -> Bool {
        isOpened ? travel <= closeThreshold : travel >= openThreshold
    }
}
