import AppKit

/// Keep a separate native window on each visited Space. A window shared
/// across Spaces stays fixed while WindowServer slides the desktops.
@MainActor
final class IslandSpacePanels {
    static let behavior: NSWindow.CollectionBehavior = [.managed, .fullScreenAuxiliary, .ignoresCycle]
    private var recent: [NotchPanel] = []

    func select(
        isHere: (NotchPanel) -> Bool = { $0.isOnActiveSpace },
        create: () -> NotchPanel
    ) -> NotchPanel {
        let selected = recent.first(where: isHere) ?? create()
        recent.removeAll { panel in
            if panel === selected { return true }
            // Removing a desktop can move its window to an occupied Space.
            if isHere(panel) {
                panel.orderOut(nil)
                return true
            }
            panel.ignoresMouseEvents = true
            panel.acceptsMouseMovedEvents = false
            return false
        }
        recent.insert(selected, at: 0)
        // Bound the number of SwiftUI trees kept alive on inactive Spaces.
        if recent.count > 6 { recent.removeLast().orderOut(nil) }
        return selected
    }

    func reset() {
        for panel in recent { panel.orderOut(nil) }
        recent.removeAll()
    }
}
