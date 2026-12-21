// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (mouse monitoring,
// press / drag / rubber band, hover-open, click-outside close, stray-click
// repair, event reposting; the file-drag detection lives in
// IslandPanelController+FileDrag.swift) —
// GPL-3.0, see LICENSE.

import AppKit

extension IslandPanelController {
    /// Grace period before a hover-open timer is cancelled. Prevents mouse
    /// jitter at the notch edge from resetting the delay.
    private static let hoverCancelGracePeriod: TimeInterval = 0.1
    /// Minimum spacing between two repaired stray clicks, so a click that
    /// lands on us again is dropped instead of looping.
    private static let strayClickRepairInterval: TimeInterval = 0.5

    func startEventMonitoring() {
        guard !eventMonitors.isActive else { return }
        eventMonitors.start { [weak self] location in
            self?.handleMouseMoved(location)
        } mouseDownHandler: { [weak self] location, isLocalEvent in
            self?.handleMouseDown(location, isLocalEvent: isLocalEvent)
        } scrollHandler: { [weak self] sample, location in
            self?.handleScroll(sample, at: location)
        } dragHandler: { [weak self] location, isMouseUp in
            if isMouseUp {
                self?.handleMouseUp(location)
            } else {
                self?.handleMouseDragged(location)
            }
        }
    }

    private func handleMouseMoved(_ screenLocation: NSPoint) {
        // Mouse moves only arrive with no button down, so any file drag
        // that we never saw end (dropped elsewhere) is over.
        if state.isFileDragActive {
            state.endFileDrag()
        }

        let inClosedSurfaceArea = isPointInClosedSurfaceArea(screenLocation)

        state.fullscreenHiding.updatePointer(
            screenLocation,
            keepsRevealed: state.notchStatus == .opened
        )

        let isOverClosedIsland = state.notchStatus == .closed && inClosedSurfaceArea
        if state.isPointerOverNotch != isOverClosedIsland {
            state.isPointerOverNotch = isOverClosedIsland
        }

        // Hover only highlights the island unless hover-to-open is on;
        // click / drag down open it.
        if isOverClosedIsland && state.hoverOpens && swipeTracker.total == .zero {
            scheduleHoverOpen()
        } else if state.notchStatus == .closed && !inClosedSurfaceArea {
            cancelHoverOpen()
        } else if !state.hoverOpens {
            cancelHoverOpenImmediately()
        }

        // A hover-opened island closes once the pointer leaves it.
        if state.notchStatus == .opened, state.notchOpenReason == .hover,
           !isPointInExpandedArea(screenLocation) {
            state.notchClose()
        }
    }

    /// - Parameter isLocalEvent: Whether the click was delivered to this app
    ///   (local monitor) or to another app (global monitor, observe-only —
    ///   reposting there would land as a duplicate click).
    private func handleMouseDown(_ screenLocation: NSPoint, isLocalEvent: Bool) {
        let inClosedSurfaceArea = isPointInClosedSurfaceArea(screenLocation)
        if inClosedSurfaceArea || isPointInExpandedArea(screenLocation) {
            state.takeOverBootAnimation()
        }
        dragPasteboardBaseline = NSPasteboard(name: .drag).changeCount

        if state.notchStatus != .opened && inClosedSurfaceArea {
            // Press grows the island; release (or dragging it down past the
            // threshold and letting go) opens it.
            cancelHoverOpenImmediately()
            beginPress(at: screenLocation, opened: false)
        } else if state.notchStatus == .opened {
            if isPointInOpenedPullArea(screenLocation) {
                beginPress(at: screenLocation, opened: true)
            }
            if !isPointInExpandedArea(screenLocation) {
                state.notchClose()
                // Repost only when our panel actually swallowed the click.
                if isLocalEvent, let panel, NSPointInRect(screenLocation, panel.frame) {
                    repostMouseDown(at: screenLocation)
                }
            }
        }
    }

    // MARK: - Press, drag and rubber band

    private func beginPress(at point: NSPoint, opened: Bool) {
        swipeTracker.reset()
        state.endPull()
        pressStart = point
        pressMoved = false
        pressWasOpened = opened
        state.isPressed = !opened
    }

    private func handleMouseDragged(_ point: NSPoint) {
        guard let start = pressStart else {
            detectFileDrag(at: point)
            return
        }
        // The island changed state under the finger.
        guard (state.notchStatus == .opened) == pressWasOpened else {
            pressStart = nil
            state.endPull()
            return
        }
        // Screen y grows upward; a drag down is a positive pull.
        let dy = start.y - point.y
        let dx = point.x - start.x
        if !pressMoved, hypot(dx, dy) < 4 { return }
        pressMoved = true

        let pull = IslandRubberBand.pull(forDrag: dy, isOpened: pressWasOpened)
        state.setPull(pull, x: IslandRubberBand.offset(dx, dimension: 26))
    }

    private func handleMouseUp(_ point: NSPoint) {
        if state.isFileDragActive {
            // Let the drop handler run first; it clears the state itself.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.state.endFileDrag()
            }
        }
        guard let start = pressStart else { return }
        pressStart = nil
        let isPast = IslandRubberBand.isPastThreshold(start.y - point.y, isOpened: pressWasOpened)
        let wasTap = !pressMoved && hypot(point.x - start.x, point.y - start.y) < 4
        state.endPull()

        guard (state.notchStatus == .opened) == pressWasOpened else { return }

        if pressWasOpened {
            if isPast { state.notchClose(byGesture: true) }
        } else if wasTap || isPast {
            state.isManuallyHidden = false
            state.isPointerOverNotch = false
            state.notchOpen(reason: .click)
        }
    }

    // MARK: - Hover open

    private func scheduleHoverOpen() {
        // Mouse re-entered during grace period — just revoke the cancel.
        hoverCancelGrace?.cancel()
        hoverCancelGrace = nil
        guard hoverTimer == nil else { return }

        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.state.notchStatus == .closed, self.state.hoverOpens,
               self.pressStart == nil, self.swipeTracker.total == .zero,
               self.isPointInClosedSurfaceArea(NSEvent.mouseLocation) {
                self.state.notchOpen(reason: .hover)
            }
            self.hoverTimer = nil
        }
        hoverTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + IslandState.hoverOpenDelay, execute: item)
    }

    private func cancelHoverOpen() {
        guard hoverTimer != nil, hoverCancelGrace == nil else { return }
        let grace = DispatchWorkItem { [weak self] in
            self?.hoverTimer?.cancel()
            self?.hoverTimer = nil
            self?.hoverCancelGrace = nil
        }
        hoverCancelGrace = grace
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverCancelGracePeriod, execute: grace)
    }

    func cancelHoverOpenImmediately() {
        hoverCancelGrace?.cancel()
        hoverCancelGrace = nil
        hoverTimer?.cancel()
        hoverTimer = nil
    }

    // MARK: - Stray clicks on a closed island

    /// Called by `NotchPanel` for every left mouse down. While closed the
    /// panel ignores mouse events, yet macOS occasionally keeps routing
    /// clicks to it. Re-assert pass-through, re-order the window and forward
    /// the click below. Returns `true` when the event must not reach SwiftUI.
    func panelReceivedMouseDown(_ event: NSEvent) -> Bool {
        guard let panel, state.notchStatus != .opened else { return false }
        let screenPoint = NSEvent.mouseLocation
        // A click on the pill itself is legitimate: the click monitor opens it.
        guard !isPointInClosedSurfaceArea(screenPoint) else { return false }

        let now = Date()
        let repost = now.timeIntervalSince(lastStrayClickRepair) > Self.strayClickRepairInterval
        panel.ignoresMouseEvents = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = false
        panel.orderFrontRegardless()
        if repost {
            lastStrayClickRepair = now
            repostMouseDown(at: screenPoint)
        }
        return true
    }

    /// Re-injects a synthetic click after the panel swallowed the original.
    private func repostMouseDown(at screenPoint: NSPoint) {
        // CG event coordinates are flipped against the primary display
        // (the one with the menu bar, `screens[0]`), not `NSScreen.main`.
        let primaryHeight = NSScreen.screens.first?.frame.height
        let flippedY = primaryHeight.map { $0 - screenPoint.y } ?? screenPoint.y
        let cgPoint = CGPoint(x: screenPoint.x, y: flippedY)

        guard let event = CGEvent(
            mouseEventSource: nil, mouseType: .leftMouseDown,
            mouseCursorPosition: cgPoint, mouseButton: .left
        ) else { return }
        event.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            CGEvent(
                mouseEventSource: nil, mouseType: .leftMouseUp,
                mouseCursorPosition: cgPoint, mouseButton: .left
            )?.post(tap: .cghidEventTap)
        }
    }
}
