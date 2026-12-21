// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (panel creation,
// positioning, panel size, paged contentRect, closed-pill hit width,
// full-screen hiding hookup, closedSurfaceRect) — GPL-3.0, see LICENSE.

import AppKit
import SwiftUI

@MainActor
final class IslandPanelController: NSObject {
    let state: IslandState
    private let spacePanels = IslandSpacePanels()
    private(set) var panel: NotchPanel?
    private(set) var notchRect: NSRect = .zero
    /// The display the island is on, resolved on every reposition.
    private(set) var targetScreen: NSScreen?

    // Mouse handling state (see IslandPanelController+Mouse.swift).
    var eventMonitors = NotchEventMonitors()
    var hoverTimer: DispatchWorkItem?
    var hoverCancelGrace: DispatchWorkItem?
    var pressStart: NSPoint?
    var pressMoved = false
    var pressWasOpened = false
    var lastStrayClickRepair: Date = .distantPast
    /// Drag pasteboard change count at the last mouse down, so only a new
    /// drag can open the file drop targets.
    var dragPasteboardBaseline = NSPasteboard(name: .drag).changeCount
    // Two-finger swipe state (see IslandPanelController+Swipe.swift).
    var swipeTracker = NotchSwipeTracker()

    init(state: IslandState) {
        self.state = state
        super.init()
        state.onStatusChange = { [weak self] status in
            guard let self else { return }
            self.cancelHoverOpenImmediately()
            self.pressStart = nil
            self.swipeTracker.reset()
            self.setInteractive(status == .opened)
        }
        state.fullscreenHiding.screenProvider = { [weak self] in
            self?.targetScreen
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceChanged(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func ensurePanel() {
        selectActivePanel()
        startEventMonitoring()
        state.fullscreenHiding.start()
    }

    @objc private func activeSpaceChanged(_ notification: Notification) {
        guard panel != nil else { return }
        selectActivePanel()
    }

    private func selectActivePanel() {
        let next = spacePanels.select(create: makePanel)
        if panel !== next {
            cancelHoverOpenImmediately()
            state.isPointerOverNotch = false
            pressStart = nil
            swipeTracker.reset()
            state.endPull()
        }
        panel = next
        positionPanel(next)
        let interactive = state.notchStatus == .opened
        next.ignoresMouseEvents = !interactive
        next.acceptsMouseMovedEvents = interactive
        // A Space change must never make the island key or raise the old desktop.
        next.orderFrontRegardless()
    }

    /// Closed: the window is click-through and the mouse monitors drive
    /// hover / press. Opened: the window takes clicks inside the island.
    func setInteractive(_ interactive: Bool) {
        guard let panel else { return }
        panel.ignoresMouseEvents = !interactive
        panel.acceptsMouseMovedEvents = interactive
        guard interactive else { return }
        positionPanel(panel)
        if state.notchOpenReason == .click {
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func screenParametersDidChange(_ notification: Notification) {
        guard let panel else { return }
        if targetScreen != NSScreen.islandTargetScreen() {
            spacePanels.reset()
            selectActivePanel()
        } else {
            positionPanel(panel)
        }
    }

    // MARK: - Panel creation

    private func makePanel() -> NotchPanel {
        let screen = NSScreen.islandTargetScreen()
        let windowFrame = screen.map { panelFrame(on: $0) } ?? .zero

        let panel = NotchPanel(
            contentRect: windowFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.level = .statusBar
        panel.sharingType = .readOnly
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = false
        // Let WindowServer carry the panel with each Space, including
        // interactive swipes and cancellations. Never animate its frame.
        panel.collectionBehavior = IslandSpacePanels.behavior
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.ignoresMouseEvents = true

        let hostingView = NotchHostingView(rootView: IslandView(state: state))
        hostingView.notchController = self
        panel.contentView = hostingView
        panel.notchController = self
        return panel
    }

    // MARK: - Positioning

    /// Always sets the frame instantly — no AppKit animation. All visual
    /// transitions are driven by SwiftUI inside this fixed-size window.
    private func positionPanel(_ panel: NSPanel) {
        guard let screen = NSScreen.islandTargetScreen() else { return }
        targetScreen = screen

        let layout = screen.islandLayout
        if state.screenLayout != layout {
            state.screenLayout = layout
        }

        let windowFrame = panelFrame(on: screen)
        if panel.frame != windowFrame {
            panel.setFrame(windowFrame, display: true)
        }

        let notchSize = screen.notchSize
        notchRect = NSRect(
            x: screen.frame.midX - notchSize.width / 2,
            y: screen.frame.maxY - notchSize.height,
            width: notchSize.width,
            height: notchSize.height
        )
    }

    private func panelFrame(on screen: NSScreen) -> NSRect {
        let size = panelSize(on: screen)
        return NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// Always the maximum (opened) panel size so the window never needs to
    /// resize (see `panelSize(notchSize:closedHeight:visibleWidth:hasNotch:)`).
    private func panelSize(on screen: NSScreen) -> CGSize {
        Self.panelSize(
            notchSize: screen.notchSize,
            closedHeight: screen.islandClosedHeight,
            visibleWidth: screen.visibleFrame.width,
            hasNotch: screen.hasNotch
        )
    }

    // MARK: - Hit testing geometry

    /// The visible island inside `bounds` (the window minus shadow insets,
    /// trimmed to the opened island while opened).
    func contentRect(in bounds: NSRect) -> NSRect {
        let horizontal = IslandChromeMetrics.openedShadowHorizontalInset
        let bottom = IslandChromeMetrics.openedShadowBottomInset
        let full = NSRect(
            x: bounds.minX + horizontal,
            y: bounds.minY + bottom,
            width: max(0, bounds.width - horizontal * 2),
            height: max(0, bounds.height - bottom)
        )
        // Opened pages are only as tall as their content; clicks below the
        // visible island go through (and close it like any outside click).
        guard state.notchStatus == .opened,
              !state.isFileDragActive,
              let screen = targetScreen else { return full }
        let header = screen.islandClosedHeight
        let content = IslandPageLayout.contentHeight(for: state, headerHeight: header)
        // A little slack below for the rubber-band stretch.
        let height = min(full.height, header + content + 6)
        let width = min(
            full.width,
            IslandPageLayout.openedWidth(for: state.page, notchWidth: screen.notchSize.width)
        )
        return NSRect(x: full.midX - width / 2, y: full.maxY - height, width: width, height: height)
    }

    func isPointInClosedSurfaceArea(_ screenPoint: NSPoint) -> Bool {
        // Hidden over a full-screen app: nothing to click until the menu
        // bar reveals the island again.
        if state.notchStatus == .closed && state.fullscreenHiding.hidesIsland { return false }
        guard let rect = closedSurfaceRect() else {
            return Self.rectContainsIncludingEdges(notchRect.insetBy(dx: -20, dy: -10), point: screenPoint)
        }
        return Self.rectContainsIncludingEdges(rect, point: screenPoint)
    }

    /// The closed pill's hit rect in screen coordinates.
    func closedSurfaceRect() -> NSRect? {
        guard let screen = targetScreen else { return nil }
        // The wings grow while an activity (album art + bars) owns them.
        let wing = V6ClosedPill.macbookWingWidth(
            activity: state.islandClosedActivity(),
            height: screen.islandClosedHeight
        )
        let closedWidth = Self.closedPanelWidth(
            notchWidth: screen.notchSize.width,
            isNotchedDisplay: screen.hasNotch,
            notchStatus: state.notchStatus,
            wingWidth: wing
        )
        return Self.closedSurfaceRect(notchRect: notchRect, closedWidth: closedWidth)
    }

    func isPointInExpandedArea(_ screenPoint: NSPoint) -> Bool {
        guard state.notchStatus == .opened else {
            return isPointInClosedSurfaceArea(screenPoint)
        }
        guard let panel else { return false }
        return Self.rectContainsIncludingEdges(contentRect(in: panel.frame), point: screenPoint)
    }

    /// Top strip of the opened island: dragging it up pushes the island
    /// back into the notch.
    func isPointInOpenedPullArea(_ screenPoint: NSPoint) -> Bool {
        guard let panel else { return false }
        let rect = contentRect(in: panel.frame)
        let strip = NSRect(x: rect.minX, y: rect.maxY - 56, width: rect.width, height: 56)
        return Self.rectContainsIncludingEdges(strip, point: screenPoint)
    }
}
