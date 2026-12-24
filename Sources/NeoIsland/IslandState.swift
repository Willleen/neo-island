// Ported from open-island (https://github.com/Willleen/open-island):
// NotchStatus / NotchOpenReason (AppModelTypes.swift), the pointer and pull
// state of IslandInteractionController (Activities/IslandInteraction.swift)
// the overlay transitions of OverlayUICoordinator.swift and the full-screen
// checks, page state and swipe page turns of AppModel+Activities.swift and
// IslandInteraction.swift — GPL-3.0, see LICENSE.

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
    /// Bumped each time a finger closes the island (swipe up / header drag
    /// up); the view plays its landing rebound on every change.
    var gestureCloseCount = 0
    private(set) var playsLanding = false
    private var bootPending = false
    var screenLayout = IslandScreenLayout()
    var notchOpenReason: NotchOpenReason?

    /// Pointer is over the closed island's hit area (drives the hover glow).
    var isPointerOverNotch = false
    /// The island is being pressed (mouse down on it, not yet released).
    var isPressed = false
    /// Live finger pull from a drag, in points. Positive stretches the
    /// island down, negative shrinks the opened island up toward the notch.
    var pullOffset: CGFloat = 0
    /// Live sideways rubber-band offset while dragging.
    var pullOffsetX: CGFloat = 0
    /// Signed horizontal travel per point of downward trackpad travel.
    /// Nil for mouse drags, upward swipes and released gestures.
    private(set) var downwardSwipeSlope: CGFloat?
    /// True while the finger drives `pullOffset` directly (no spring).
    var isPulling = false
    /// Persisted interaction settings (hover-open, swipes, pull strength).
    let preferences: IslandPreferences
    var hoverOpens: Bool {
        get { preferences.hoverOpens }
        set { preferences.hoverOpens = newValue }
    }
    var pullStrength: Double { preferences.pullStrength }
    /// Set by a two-finger swipe right on the closed island; a swipe left
    /// on the notch (or a click) brings it back.
    var isManuallyHidden = false
    var idleRevealed = false
    /// Tucks the closed island away while a full-screen app owns its display.
    let fullscreenHiding: FullscreenHidingController
    /// What is playing (music card, closed-pill artwork).
    let nowPlaying: NowPlayingController
    /// Short-lived indicators that flash on the closed island.
    let transientActivities = IslandTransientActivityCenter()
    /// Mirrors the Clock app's timer (closed countdown, timer cards).
    let countdown: CountdownTimerController
    /// Upcoming events (closed "in N min", widgets tile).
    let calendar: CalendarActivityController
    /// Files parked on the widgets page.
    let shelf: ShelfStore
    /// Opt-in local clipboard history shown alongside the shelf.
    let clipboard: ClipboardHistoryStore
    /// Native Quick Look panel for shelf files, screenshots, and media.
    let quickLook = ShelfQuickLookController()
    /// Selected strip when both file shelf and clipboard history are enabled.
    var shelfTab: ShelfTab = .files
    /// Files are being dragged onto the island: the opened island shows
    /// the AirDrop / shelf drop targets instead of its page.
    var isFileDragActive = false
    /// The island was opened from the closed timer, so the activity page
    /// leads with the timer even while music is loaded.
    var openedOnTimer = false

    /// Page shown in the opened island.
    var page: IslandPage = .activity
    /// Fractional page index while the fingers are down. The committed
    /// page stays put until release.
    var pagePreview: CGFloat?
    var pagePosition: CGFloat { pagePreview ?? CGFloat(page.rawValue) }

    /// The closed island is tucked into the notch. Never while opened or
    /// popping.
    var isIslandTuckedAway: Bool {
        guard notchStatus == .closed else { return false }
        if fullscreenHiding.hidesIsland { return true }
        return isManuallyHidden || (isIdle && !idleRevealed)
    }

    init(
        preferences: IslandPreferences = IslandPreferences(),
        fullscreenHiding: FullscreenHidingController = FullscreenHidingController(),
        nowPlaying: NowPlayingController = NowPlayingController(),
        countdown: CountdownTimerController = CountdownTimerController(),
        calendar: CalendarActivityController = CalendarActivityController(),
        shelf: ShelfStore = ShelfStore(),
        clipboard: ClipboardHistoryStore = ClipboardHistoryStore()
    ) {
        self.preferences = preferences
        self.fullscreenHiding = fullscreenHiding
        self.nowPlaying = nowPlaying
        self.countdown = countdown
        self.calendar = calendar
        self.shelf = shelf
        self.clipboard = clipboard
        countdown.onFinish = { [weak self] in
            self?.handleCountdownFinished()
        }
        fullscreenHiding.onEnterFullscreen = { [weak self] in
            guard let self else { return }
            self.isPointerOverNotch = false
            self.idleRevealed = false
            self.notchClose()
        }
    }

    /// Called after every status change so the panel can switch between
    /// click-through (closed) and interactive (opened).
    @ObservationIgnored
    var onStatusChange: ((NotchStatus) -> Void)?

    static let hoverOpenDelay: TimeInterval = 0.22

    // MARK: - Pull

    func setPull(_ raw: CGFloat, x rawX: CGFloat = 0, swipeSlope: CGFloat? = nil) {
        downwardSwipeSlope = swipeSlope
        playsLanding = false
        isPulling = true
        pullOffset = raw * CGFloat(pullStrength)
        pullOffsetX = rawX * CGFloat(pullStrength)
    }

    func endPull() {
        pagePreview = nil
        downwardSwipeSlope = nil
        isPulling = false
        isPressed = false
        pullOffset = 0
        pullOffsetX = 0
    }

    // MARK: - Two-finger swipes

    /// - Opened: swipe up closes, left / right turn the page.
    /// - Closed: swipe down opens, swipe right hides the island into the notch.
    /// - Hidden: swipe left springs it back out to the closed pill, swipe
    ///   down opens it.
    func handleNotchSwipe(_ direction: NotchSwipeDirection) {
        switch (notchStatus, direction) {
        case (.opened, .up):
            notchClose(byGesture: true)
        case (.opened, .left):
            // Fingers move left: the page to the right slides in.
            moveIslandPage(by: 1)
        case (.opened, .right):
            moveIslandPage(by: -1)
        case (.opened, _):
            return
        case (_, .left) where isIslandTuckedAway && !fullscreenHiding.hidesIsland:
            revealClosedIsland()
        case (_, .down):
            isManuallyHidden = false
            notchOpen(reason: .click)
        case (_, .right):
            idleRevealed = false
            isManuallyHidden = true
        case (_, .left), (_, .up):
            return
        }
    }

    /// Menu bar Hide / Show: works in any state; hiding an opened island
    /// closes it straight into the notch.
    func toggleManualHide() {
        if canRevealIsland {
            revealClosedIsland()
        } else {
            isManuallyHidden = true
            if notchStatus == .opened { notchClose() }
        }
    }

    /// Whether a swipe in `direction` would do anything right now.
    func swipeHasEffect(_ direction: NotchSwipeDirection) -> Bool {
        switch (notchStatus, direction) {
        case (.opened, .up): return true
        case (.opened, .left): return canMoveIslandPage(by: 1)
        case (.opened, .right): return canMoveIslandPage(by: -1)
        case (.opened, _): return false
        case (_, .left): return isIslandTuckedAway && !fullscreenHiding.hidesIsland
        case (_, .down): return true
        case (_, .right): return !isIslandTuckedAway
        case (_, .up): return false
        }
    }

    // MARK: - Overlay transitions

    /// The window stays at a fixed (opened) size at all times. All visual
    /// transitions are driven by SwiftUI `.animation()` modifiers reacting
    /// to `notchStatus` changes — no AppKit animation, no window resize.
    func toggleOverlay() {
        if notchStatus == .closed {
            isManuallyHidden = false
            notchOpen(reason: .click)
        } else {
            notchClose()
        }
    }

    func notchOpen(reason: NotchOpenReason) {
        bootPending = false
        idleRevealed = false
        playsLanding = false
        endPull()
        isPointerOverNotch = false
        if notchStatus != .opened { resetIslandPage() }
        notchOpenReason = reason
        notchStatus = .opened
        onStatusChange?(.opened)
    }

    /// - Parameter byGesture: a swipe up or a drag up on the header closed
    ///   it; the view then plays a landing rebound.
    func notchClose(byGesture: Bool = false) {
        bootPending = false
        endPull()
        playsLanding = byGesture && notchStatus == .opened
        if playsLanding { gestureCloseCount &+= 1 }
        notchOpenReason = nil
        notchStatus = .closed
        onStatusChange?(.closed)
    }

    func notchPop() {
        guard notchStatus == .closed, !isPressed, !isPulling, !isManuallyHidden, !fullscreenHiding.hidesIsland else { return }
        playsLanding = false
        notchStatus = .popping
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard self?.notchStatus == .popping else { return }
            self?.notchStatus = .closed
        }
    }

    func takeOverBootAnimation() {
        bootPending = false
        if notchOpenReason == .boot { notchOpenReason = .click }
    }

    func performBootAnimation() {
        bootPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.bootPending, self.notchStatus == .closed,
                  !self.isPressed, !self.isPulling, !self.isIslandTuckedAway else { return }
            self.notchOpen(reason: .boot)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard self?.notchOpenReason == .boot, self?.isPulling == false else { return }
                self?.notchClose()
            }
        }
    }
}
