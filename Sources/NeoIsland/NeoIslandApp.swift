import AppKit
import SwiftUI

@main
struct NeoIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Neo Island", systemImage: "capsule.fill") {
            Button(appDelegate.state.notchStatus == .opened ? "Collapse Island" : "Expand Island") {
                appDelegate.state.toggleOverlay()
            }
            Button(appDelegate.state.canRevealIsland ? "Show Island" : "Hide Island") {
                appDelegate.state.toggleManualHide()
            }
            Button("Pop Island") {
                appDelegate.state.notchPop()
            }
            Toggle("Open on Hover", isOn: Binding(
                get: { appDelegate.state.hoverOpens },
                set: { appDelegate.state.hoverOpens = $0 }
            ))
            LaunchAtLoginToggle()
            Divider()
            SettingsMenuButton()
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }

        Settings {
            SettingsView(state: appDelegate.state)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = IslandState()
    private lazy var panelController = IslandPanelController(state: state)

    func applicationWillTerminate(_ notification: Notification) {
        state.quickLook.closeIfVisible()
        state.clipboard.stop()
        panelController.removePanel()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panelController.ensurePanel()
        state.nowPlaying.start()
        state.countdown.start()
        state.calendar.start()
        state.clipboard.start()
    }
}
