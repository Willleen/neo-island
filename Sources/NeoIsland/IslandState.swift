// Ported from open-island (https://github.com/Willleen/open-island):
// NotchStatus / NotchOpenReason (AppModelTypes.swift), the pointer and pull
// state of IslandInteractionController (Activities/IslandInteraction.swift)
// and the overlay transitions of OverlayUICoordinator.swift — GPL-3.0, see LICENSE.

import CoreGraphics
import Foundation
import Observation

enum NotchStatus: Equatable {
    case closed
    case opened
    case popping
}

enum NotchOpenReason: Equatable {
    case click
    case hover
    case boot
}

/// Measurements of the screen the island is on. The panel controller
/// resolves the screen once and hands these to the view, so the window and
/// the drawn island never disagree on a multi-monitor setup.
struct IslandScreenLayout: Equatable {
    var notchWidth: CGFloat = 190
    var closedHeight: CGFloat = 24
    var hasNotch = false
}

@MainActor
@Observable
final class IslandState {
    var notchStatus: NotchStatus = .closed
    var screenLayout = IslandScreenLayout()
    var notchOpenReason: NotchOpenReason?

    var title = "Neo Island"
    var subtitle = "Ready to build"

    /// Pointer is over the closed island's hit area (drives the hover glow).
    var isPointerOverNotch = false
    /// The island is being pressed (mouse down on it, not yet released).
    var isPressed = false
    /// Live finger pull from a drag, in points. Positive stretches the
    /// island down, negative shrinks the opened island up toward the notch.
    var pullOffset: CGFloat = 0
    /// Live sideways rubber-band offset while dragging.
    var pullOffsetX: CGFloat = 0
    /// True while the finger drives `pullOffset` directly (no spring).
    var isPulling = false
    /// Off by default: hovering only highlights the island.
    var hoverOpens = false
    /// How much the island stretches under a drag (0.15 = subtle rubber band).
    var pullStrength: Double = 0.15

    /// Called after every status change so the panel can switch between
    /// click-through (closed) and interactive (opened).
    @ObservationIgnored
    var onStatusChange: ((NotchStatus) -> Void)?

    static let hoverOpenDelay: TimeInterval = 0.15

    // MARK: - Pull

    func setPull(_ raw: CGFloat, x rawX: CGFloat = 0) {
        isPulling = true
        pullOffset = raw * CGFloat(pullStrength)
        pullOffsetX = rawX * CGFloat(pullStrength)
    }

    func endPull() {
        isPulling = false
        isPressed = false
        pullOffset = 0
        pullOffsetX = 0
    }

    // MARK: - Overlay transitions

    /// The window stays at a fixed (opened) size at all times. All visual
    /// transitions are driven by SwiftUI `.animation()` modifiers reacting
    /// to `notchStatus` changes — no AppKit animation, no window resize.
    func toggleOverlay() {
        if notchStatus == .closed {
            notchOpen(reason: .click)
        } else {
            notchClose()
        }
    }

    func notchOpen(reason: NotchOpenReason) {
        notchOpenReason = reason
        notchStatus = .opened
        onStatusChange?(.opened)
    }

    func notchClose() {
        notchOpenReason = nil
        notchStatus = .closed
        onStatusChange?(.closed)
    }

    func notchPop() {
        guard notchStatus == .closed else { return }
        notchStatus = .popping
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard self?.notchStatus == .popping else { return }
            self?.notchStatus = .closed
        }
    }

    func performBootAnimation() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.notchOpen(reason: .boot)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard self?.notchOpenReason == .boot else { return }
                self?.notchClose()
            }
        }
    }
}
