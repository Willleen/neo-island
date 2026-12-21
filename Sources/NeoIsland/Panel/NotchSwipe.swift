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
    var timestamp: TimeInterval

    /// Builds a sample from an `NSEvent` of type `.scrollWheel`.
    /// Returns nil for mouse wheels (no precise deltas) and momentum events.
    init?(event: NSEvent) {
        guard event.type == .scrollWheel, event.hasPreciseScrollingDeltas else { return nil }
        if !event.momentumPhase.isEmpty {
            // A terminal finger phase may coincide with the first momentum
            // event. Finish tracking without adding its inertial travel.
            guard event.phase.contains(.ended) || event.phase.contains(.cancelled) else { return nil }
            self.init(phase: event.phase.contains(.cancelled) ? .cancelled : .ended,
                      deltaX: 0, deltaY: 0, timestamp: event.timestamp)
            return
        }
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
        self.init(phase: phase, deltaX: event.scrollingDeltaX * sign, deltaY: event.scrollingDeltaY * sign,
                  timestamp: event.timestamp)
    }

    init(phase: Phase, deltaX: CGFloat, deltaY: CGFloat, timestamp: TimeInterval = 0) {
        self.timestamp = timestamp
        self.phase = phase
        self.deltaX = deltaX
        self.deltaY = deltaY
    }
}

/// Preview and release share the same axis. Only hide/reveal commits
/// during contact, so the opened island's pages can be scrubbed back.
struct NotchSwipeTracker: Sendable {
    enum Axis: Sendable { case horizontal, vertical }

    static let threshold: CGFloat = 36
    private static let pageThreshold: CGFloat = 60
    static let dominance: CGFloat = 1.4
    private static let lockDistance: CGFloat = 8

    private(set) var total: CGSize = .zero
    private(set) var axis: Axis?
    private(set) var isTracking = false
    private(set) var hasFiredInGesture = false
    private var motion = SwipeReleaseMotion()

    mutating func handle(_ sample: NotchScrollSample, paging: Bool = false) -> NotchSwipeDirection? {
        switch sample.phase {
        case .began:
            reset()
            isTracking = true
        case .changed, .ended:
            guard isTracking else { return nil }
        case .cancelled:
            reset()
            return nil
        case .other:
            return nil
        }

        let ended = sample.phase == .ended
        defer { if ended { reset() } }
        guard !hasFiredInGesture else { return nil }
        total.width += sample.deltaX
        total.height += sample.deltaY
        motion.record(total, at: sample.timestamp)
        if axis == nil {
            axis = Self.dominantAxis(dx: total.width, dy: total.height, minimum: Self.lockDistance)
        }
        guard let axis else { return nil }
        let distance = axis == .horizontal ? total.width : total.height
        let immediate = axis == .horizontal && !paging
        guard ended || immediate else { return nil }

        if !immediate {
            let release = motion.release(on: axis)
            let required = axis == .horizontal ? Self.pageThreshold : Self.threshold
            guard !release.reversed, abs(distance) >= required || release.flick else { return nil }
        } else {
            guard abs(distance) >= Self.threshold else { return nil }
        }
        hasFiredInGesture = true
        return Self.direction(axis: axis, distance: distance)
    }

    mutating func reset() { self = Self() }

    private static func dominantAxis(dx: CGFloat, dy: CGFloat, minimum: CGFloat) -> Axis? {
        let ax = abs(dx), ay = abs(dy)
        if ax >= minimum, ax >= ay * dominance { return .horizontal }
        if ay >= minimum, ay >= ax * dominance { return .vertical }
        return nil
    }

    private static func direction(axis: Axis, distance: CGFloat) -> NotchSwipeDirection {
        switch axis {
        case .horizontal: return distance > 0 ? .right : .left
        case .vertical: return distance > 0 ? .down : .up
        }
    }

    static func classify(dx: CGFloat, dy: CGFloat) -> NotchSwipeDirection? {
        guard let axis = dominantAxis(dx: dx, dy: dy, minimum: threshold) else { return nil }
        return direction(axis: axis, distance: axis == .horizontal ? dx : dy)
    }
}
