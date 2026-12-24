// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (NotchPanel,
// NotchHostingView, NotchEventMonitors; scroller workarounds left out) — GPL-3.0, see LICENSE.

import AppKit
import Quartz
import SwiftUI

// MARK: - NotchPanel

final class NotchPanel: NSPanel {
    weak var notchController: IslandPanelController?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// A hover-opened island is ordered front without becoming key. AppKit
    /// treats the first click on a non-key window as a "make key" click and
    /// drops it unless the hit view accepts first mouse. Become key before
    /// AppKit inspects the click so it is delivered on the first press.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            if notchController?.panelReceivedMouseDown(event) == true {
                return
            }
            if !isKeyWindow, !ignoresMouseEvents {
                makeKey()
            }
        }
        super.sendEvent(event)
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        MainActor.assumeIsolated {
            notchController?.state.quickLook.items.isEmpty == false
        }
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        guard let panel else { return }
        MainActor.assumeIsolated {
            notchController?.state.quickLook.beginControl(of: panel)
        }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        guard let panel else { return }
        MainActor.assumeIsolated {
            notchController?.state.quickLook.endControl(of: panel)
        }
    }
}

// MARK: - NotchHostingView

final class NotchHostingView<Content: View>: NSHostingView<Content> {
    weak var notchController: IslandPanelController?

    override var isOpaque: Bool {
        false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        // With nonactivatingPanel, hover-opened panels aren't key, so a
        // SwiftUI Button may consume the first click for key acquisition
        // instead of firing its action.
        window?.makeKey()
        super.mouseDown(with: event)
    }

    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureTransparency()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Only the visible island takes clicks; the transparent rest of the
    /// window lets them through.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let controller = notchController,
              controller.contentRect(in: bounds).contains(point) else {
            return nil
        }
        return super.hitTest(point) ?? self
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureTransparency()
    }

    private func configureTransparency() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}

// MARK: - NotchEventMonitors

@MainActor
final class NotchEventMonitors {
    private var globalMoveMonitor: Any?
    private var localMoveMonitor: Any?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var globalScrollMonitor: Any?
    private var localScrollMonitor: Any?
    private var globalDragMonitor: Any?
    private var localDragMonitor: Any?

    var isActive: Bool { globalMoveMonitor != nil }

    /// Registers coalesced mouse-move monitors plus click monitors for both
    /// event destinations. The click handler receives `isLocalEvent: true`
    /// from the local monitor (event delivered to this app) and `false` from
    /// the global monitor (event delivered to another app, observe-only).
    func start(
        mouseMoveHandler: @MainActor @escaping @Sendable (NSPoint) -> Void,
        mouseDownHandler: @MainActor @escaping @Sendable (NSPoint, _ isLocalEvent: Bool) -> Void,
        scrollHandler: @MainActor @escaping @Sendable (NotchScrollSample, NSPoint) -> Void,
        dragHandler: @MainActor @escaping @Sendable (NSPoint, _ isMouseUp: Bool) -> Void
    ) {
        globalMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.schedulePointerUpdate(mouseMoveHandler)
        }

        localMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.schedulePointerUpdate(mouseMoveHandler)
            return event
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in
            let location = NSEvent.mouseLocation
            Task { @MainActor in mouseDownHandler(location, false) }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            let location = NSEvent.mouseLocation
            Task { @MainActor in mouseDownHandler(location, true) }
            return event
        }

        // Trackpad two-finger scrolls (no Accessibility permission needed
        // for scroll monitors). Mouse wheels and momentum are filtered out.
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { event in
            guard let sample = NotchScrollSample(event: event) else { return }
            let location = NSEvent.mouseLocation
            Task { @MainActor in scrollHandler(sample, location) }
        }

        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard let sample = NotchScrollSample(event: event) else { return event }
            let location = NSEvent.mouseLocation
            Task { @MainActor in scrollHandler(sample, location) }
            return event
        }

        // Press-and-drag on the island (rubber-band pull).
        globalDragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { event in
            let isUp = event.type == .leftMouseUp
            let location = NSEvent.mouseLocation
            Task { @MainActor in dragHandler(location, isUp) }
        }

        localDragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { event in
            let isUp = event.type == .leftMouseUp
            let location = NSEvent.mouseLocation
            Task { @MainActor in dragHandler(location, isUp) }
            return event
        }
    }

    // Sample the latest location at delivery so the last move across an
    // edge is never lost, even if the pointer stops between updates.
    private var pendingMove: DispatchWorkItem?

    private func schedulePointerUpdate(_ handler: @MainActor @escaping @Sendable (NSPoint) -> Void) {
        guard pendingMove == nil else { return }
        let update = DispatchWorkItem { [weak self] in
            self?.pendingMove = nil
            guard self != nil, NSEvent.pressedMouseButtons == 0 else { return }
            handler(NSEvent.mouseLocation)
        }
        pendingMove = update
        DispatchQueue.main.async(execute: update)
    }

    func stop() {
        pendingMove?.cancel()
        pendingMove = nil
        for monitor in [globalMoveMonitor, localMoveMonitor, globalClickMonitor,
                        localClickMonitor, globalScrollMonitor, localScrollMonitor,
                        globalDragMonitor, localDragMonitor] {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
        globalMoveMonitor = nil
        localMoveMonitor = nil
        globalClickMonitor = nil
        localClickMonitor = nil
        globalScrollMonitor = nil
        localScrollMonitor = nil
        globalDragMonitor = nil
        localDragMonitor = nil
    }
}
