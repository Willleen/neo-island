import AppKit
import SwiftUI

/// Menu bar "Launch at Login" toggle backed by `LaunchAtLoginService`.
/// Login items only work from a real bundle (`scripts/package-app.sh`); under
/// `swift run` registration fails and the error is logged.
struct LaunchAtLoginToggle: View {
    private let service = LaunchAtLoginService.shared

    var body: some View {
        Toggle("Launch at Login", isOn: Binding(
            get: { service.isEnabled },
            set: { newValue in
                do {
                    try service.setEnabled(newValue)
                } catch {
                    NSLog("NeoIsland: launch at login update failed: \(error)")
                }
            }
        ))
        // Opening an LSUIElement app's menu doesn't activate it, so also
        // re-read the status each time the menu builds the toggle.
        .onAppear { service.refresh() }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification
        )) { _ in
            service.refresh()
        }
    }
}
