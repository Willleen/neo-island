import AppKit
import SwiftUI

@main
struct NeoIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Neo Island", systemImage: "capsule.fill") {
            Button(appDelegate.state.isExpanded ? "Collapse Island" : "Expand Island") {
                appDelegate.state.toggleExpanded()
            }
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = IslandState()
    private var panelController: IslandPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let controller = IslandPanelController(state: state)
        controller.show()
        panelController = controller
    }
}
