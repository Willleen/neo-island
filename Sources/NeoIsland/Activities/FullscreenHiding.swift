// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/FullscreenHiding.swift (FullscreenHidingController;
// the SkyLight detector lives in FullscreenSpaceDetector.swift) — GPL-3.0, see LICENSE.

import AppKit
import ApplicationServices
import Foundation
import Observation

/// Hides the island while a full-screen app owns the island's display, and
/// shows it again when the pointer reaches the top edge (where macOS
/// reveals the menu bar), like the menu bar itself.
@MainActor
@Observable
final class FullscreenHidingController {
    static let enabledDefaultsKey = "interaction.hideInFullscreen"
    /// Pointer must touch the very top edge to reveal, like the menu bar.
    nonisolated static let revealEdge: CGFloat = 3
    /// Extra room below the menu bar before the island hides again.
    nonisolated static let hideSlack: CGFloat = 10

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled { start() } else { stop() }
        }
    }

    /// The island's display is showing a full-screen space.
    private(set) var isFullscreen = false
    /// The pointer is up in the (auto-shown) menu bar.
    private(set) var isMenuBarRevealed = false

    /// The island is hidden because of a full-screen app.
    var hidesIsland: Bool {
        isEnabled && isFullscreen && !isMenuBarRevealed
    }

    @ObservationIgnored
    var onEnterFullscreen: (() -> Void)?

    /// The display the island sits on.
    @ObservationIgnored
    var screenProvider: (() -> NSScreen?)?

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private var observers: [NSObjectProtocol] = []
    @ObservationIgnored
    private let detectFullscreen: (NSScreen?) -> Bool
    @ObservationIgnored
    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastProbeAt: ContinuousClock.Instant?

    @ObservationIgnored
    private var pendingSpaceChange = false

    private static let minimumProbeInterval: Duration = .milliseconds(50)
    private static let probeOffsets: [Duration] = [
        .milliseconds(250),
        .milliseconds(600), .milliseconds(1_200),
    ]

    init(
        defaults: UserDefaults = .standard,
        detectFullscreen: @escaping (NSScreen?) -> Bool = { screen in
            screen.map { FullscreenSpaceDetector.isFullscreenSpace(on: $0) } ?? false
        }
    ) {
        self.defaults = defaults
        self.detectFullscreen = detectFullscreen
        defaults.register(defaults: [Self.enabledDefaultsKey: true])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
    }

    func start() {
        guard isEnabled, observers.isEmpty else { return }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        let names: [(NotificationCenter, Notification.Name)] = [
            (workspaceCenter, NSWorkspace.activeSpaceDidChangeNotification),
            (workspaceCenter, NSWorkspace.didActivateApplicationNotification),
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
        ]
        for (center, name) in names {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshSoon(spaceChanged: name == NSWorkspace.activeSpaceDidChangeNotification)
                }
            }
            observers.append(observer)
        }
        refresh()
    }

    func stop() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for observer in observers {
            workspaceCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        refreshTask?.cancel()
        refreshTask = nil
        lastProbeAt = nil
        pendingSpaceChange = false
        isFullscreen = false
        isMenuBarRevealed = false
    }

    /// App activation, Space changes, and display changes can report the
    /// same transition. Share the follow-up checks and limit how often they
    /// query WindowServer. Let Space and activation notifications settle
    /// before acting on the destination, including cancelled swipes.
    func refreshSoon(spaceChanged: Bool = false) {
        guard isEnabled else { return }
        pendingSpaceChange = pendingSpaceChange || spaceChanged
        refreshTask?.cancel()
        let clock = ContinuousClock()
        refreshTask = Task { [weak self] in
            guard let firstProbe = self?.nextProbeTime(clock: clock) else { return }
            for offset in Self.probeOffsets {
                guard let earliest = self?.nextProbeTime(clock: clock) else { return }
                // A busy main thread can make several deadlines expire at once.
                let deadline = max(firstProbe.advanced(by: offset), earliest)
                if deadline > clock.now {
                    try? await clock.sleep(until: deadline)
                }
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
            if !Task.isCancelled { self?.refreshTask = nil }
        }
    }

    private func nextProbeTime(clock: ContinuousClock) -> ContinuousClock.Instant {
        let now = clock.now
        guard let lastProbeAt else { return now }
        return max(now, lastProbeAt.advanced(by: Self.minimumProbeInterval))
    }

    func refresh() {
        guard isEnabled else { return }
        let next = detectFullscreen(screenProvider?() ?? NSScreen.main)
        lastProbeAt = .now
        let arrival = next && (!isFullscreen || pendingSpaceChange)
        pendingSpaceChange = false
        isFullscreen = next
        if arrival || !next { isMenuBarRevealed = false }
        if arrival { onEnterFullscreen?() }
    }

    /// Called from the mouse-move monitor.
    func updatePointer(_ point: NSPoint, keepsRevealed: Bool) {
        guard isEnabled, isFullscreen, let screen = screenProvider?() ?? NSScreen.main else { return }
        let menuBarHeight = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 24
        let next = Self.revealState(
            isRevealed: isMenuBarRevealed,
            pointer: point,
            screenFrame: screen.frame,
            menuBarHeight: menuBarHeight,
            keepsRevealed: keepsRevealed
        )
        if next != isMenuBarRevealed {
            isMenuBarRevealed = next
        }
    }

    /// Reveal when the pointer touches the top edge; stay revealed while it
    /// is in the menu bar (or over the island); hide once it moves below.
    nonisolated static func revealState(
        isRevealed: Bool,
        pointer: NSPoint,
        screenFrame: NSRect,
        menuBarHeight: CGFloat,
        keepsRevealed: Bool
    ) -> Bool {
        guard pointer.x >= screenFrame.minX, pointer.x <= screenFrame.maxX,
              pointer.y <= screenFrame.maxY + 1, pointer.y >= screenFrame.minY else {
            return false
        }
        if keepsRevealed { return isRevealed }
        if pointer.y >= screenFrame.maxY - revealEdge { return true }
        if isRevealed { return pointer.y >= screenFrame.maxY - menuBarHeight - hideSlack }
        return false
    }
}
