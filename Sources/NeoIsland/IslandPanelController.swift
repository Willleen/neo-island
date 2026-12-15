import AppKit
import SwiftUI

@MainActor
final class IslandPanelController {
    private let panel: NSPanel
    private let panelSize = CGSize(width: 396, height: 148)

    init(state: IslandState) {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle,
        ]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false

        let hostingView = NSHostingView(rootView: IslandView(state: state))
        hostingView.frame = NSRect(origin: .zero, size: panelSize)
        panel.contentView = hostingView

        self.panel = panel
        reposition()
    }

    func show() {
        reposition()
        panel.orderFrontRegardless()
    }

    func reposition() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let origin = CGPoint(
            x: screen.frame.midX - panelSize.width / 2,
            y: screen.frame.maxY - panelSize.height
        )
        panel.setFrame(NSRect(origin: origin, size: panelSize), display: true)
    }
}
