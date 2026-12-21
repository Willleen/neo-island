// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/IslandInteraction.swift — GPL-3.0, see LICENSE.

import AppKit

// MARK: - Two-finger swipe on the notch

enum NotchSwipeDirection: Equatable, Sendable {
    case left
    case right
    case up
    case down
}

/// One scroll-wheel sample from the trackpad, already converted to finger
/// direction (positive x = fingers moved right, positive y = fingers moved
/// down), independent of the "natural scrolling" setting.
struct NotchScrollSample: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        case began
        case changed
        case ended
        case cancelled
        /// Momentum scrolling or a plain mouse wheel; ignored.
        case other
    }

    var phase: Phase
    var deltaX: CGFloat
    var deltaY: CGFloat

    /// Builds a sample from an `NSEvent` of type `.scrollWheel`.
    /// Returns nil for mouse wheels (no precise deltas) and momentum events.
    init?(event: NSEvent) {
        guard event.type == .scrollWheel, event.hasPreciseScrollingDeltas else { return nil }
        guard event.momentumPhase.isEmpty else { return nil }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        let phase: Phase
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            phase = .began
        } else if event.phase.contains(.changed) {
            phase = .changed
        } else if event.phase.contains(.cancelled) {
            phase = .cancelled
        } else if event.phase.contains(.ended) {
            phase = .ended
        } else {
            phase = .other
        }
        self.init(phase: phase, deltaX: event.scrollingDeltaX * sign, deltaY: event.scrollingDeltaY * sign)
    }

    init(phase: Phase, deltaX: CGFloat, deltaY: CGFloat) {
        self.phase = phase
        self.deltaX = deltaX
        self.deltaY = deltaY
    }
}

/// Accumulates one two-finger scroll and reports a direction once the
/// fingers have travelled far enough along one axis. Fires at most once per
/// gesture.
struct NotchSwipeTracker: Sendable {
    static let threshold: CGFloat = 36
    /// The dominant axis must beat the other by this factor.
    static let dominance: CGFloat = 1.4

    private var totalX: CGFloat = 0
    private var totalY: CGFloat = 0
    private(set) var isTracking = false
    private var hasFired = false

    mutating func handle(_ sample: NotchScrollSample) -> NotchSwipeDirection? {
        switch sample.phase {
        case .began:
            reset()
            isTracking = true
            totalX = sample.deltaX
            totalY = sample.deltaY
        case .changed:
            guard isTracking else { return nil }
            totalX += sample.deltaX
            totalY += sample.deltaY
        case .ended:
            defer { reset() }
            guard isTracking, !hasFired else { return nil }
            return Self.classify(dx: totalX + sample.deltaX, dy: totalY + sample.deltaY)
        case .cancelled:
            reset()
            return nil
        case .other:
            return nil
        }

        guard !hasFired, let direction = Self.classify(dx: totalX, dy: totalY) else { return nil }
        // Let a vertical pull reverse before lift-off. Page turns stay immediate.
        guard direction == .left || direction == .right else { return nil }
        hasFired = true
        return direction
    }

    /// Finger travel so far in the current gesture.
    var total: CGSize {
        isTracking ? CGSize(width: totalX, height: totalY) : .zero
    }

    var hasFiredInGesture: Bool { hasFired }

    mutating func reset() {
        totalX = 0
        totalY = 0
        isTracking = false
        hasFired = false
    }

    static func classify(dx: CGFloat, dy: CGFloat) -> NotchSwipeDirection? {
        let ax = abs(dx)
        let ay = abs(dy)
        if ax >= threshold, ax >= ay * dominance {
            return dx > 0 ? .right : .left
        }
        if ay >= threshold, ay >= ax * dominance {
            return dy > 0 ? .down : .up
        }
        return nil
    }
}
