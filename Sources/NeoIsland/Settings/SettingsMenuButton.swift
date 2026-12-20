// The activate-then-bring-forward dance follows open-island
// (https://github.com/Willleen/open-island), Sources/OpenIslandApp/AppModel.swift
// (showSettings) — GPL-3.0, see LICENSE.

import AppKit
import SwiftUI

/// "Settings…" (⌘,) in the menu bar extra. Neo Island is an accessory app,
/// so it has to activate itself or the Settings window opens behind the
/// frontmost app.
struct SettingsMenuButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
            DispatchQueue.main.async {
                Self.bringSettingsWindowForward()
            }
        }
        .keyboardShortcut(",", modifiers: .command)
    }

    @MainActor
    private static func bringSettingsWindowForward() {
        let window = NSApp.windows.first {
            $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window"
                || $0.title.hasSuffix("Settings")
        }
        window?.orderFrontRegardless()
        window?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }
}
