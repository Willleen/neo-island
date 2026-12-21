import Foundation

/// A brief history of actual finger movement. Never integrate the
/// system's post-release momentum events into the next gesture.
struct SwipeReleaseMotion: Sendable {
    private static let window: TimeInterval = 0.08
    private static let verticalMinimum: CGFloat = 16
    private static let pageMinimum: CGFloat = 32
    private static let flickSpeed: CGFloat = 480
    private var history: [(time: TimeInterval, travel: CGSize)] = []

    mutating func record(_ travel: CGSize, at time: TimeInterval) {
        if let last = history.last, time < last.time { history.removeAll() }
        history.removeAll { time - $0.time > Self.window }
        if history.last?.time == time { history.removeLast() }
        history.append((time, travel))
    }

    func release(on axis: NotchSwipeTracker.Axis) -> (flick: Bool, reversed: Bool) {
        guard let first = history.first, let last = history.last,
              last.time > first.time else { return (false, false) }
        func coordinate(_ point: CGSize) -> CGFloat {
            axis == .horizontal ? point.width : point.height
        }
        let distance = coordinate(last.travel)
        let sign: CGFloat = distance < 0 ? -1 : 1
        let travel = (distance - coordinate(first.travel)) * sign
        let speed = travel / max(0.016, last.time - first.time)
        let retreat = history.reduce(CGFloat.zero) {
            max($0, (coordinate($1.travel) - distance) * sign)
        }
        let minimum = axis == .horizontal ? Self.pageMinimum : Self.verticalMinimum
        let flick = abs(distance) >= minimum && speed >= Self.flickSpeed && retreat < 4
        return (flick, retreat >= 12)
    }
}
