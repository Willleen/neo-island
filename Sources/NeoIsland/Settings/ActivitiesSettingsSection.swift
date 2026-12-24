// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/ActivitiesSettingsPane.swift (timer, now
// playing, calendar and file shelf sections; the paused-grace stepper is
// left out until a view uses it) — GPL-3.0, see LICENSE.

import SwiftUI

/// Settings -> General -> Activities. Per-activity toggles (each live
/// activity that can take over the island).
struct ActivitiesSettingsSection: View {
    let state: IslandState

    private var nowPlaying: NowPlayingController { state.nowPlaying }

    var body: some View {
        Section("Timer") {
            Toggle("Show the Clock app timer in the island", isOn: Binding(
                get: { state.countdown.isEnabled },
                set: { state.countdown.isEnabled = $0 }
            ))
            Text("Mirrors the timer you start in the macOS Clock app: the closed island shows the time left, and the expanded island shows a card while it runs. Pause or cancel it in Clock.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Now playing") {
            Toggle("Show what's playing", isOn: Binding(
                get: { nowPlaying.isEnabled },
                set: { nowPlaying.isEnabled = $0 }
            ))
            if nowPlaying.isEnabled {
                LabeledContent("Source") {
                    Text(backendLabel)
                        .foregroundStyle(.secondary)
                }
            }
            Text("Playing music takes over the closed island with its artwork; the expanded island has playback controls. To see every app (browsers, Podcasts…) on macOS 15.4 and later, install media-control: brew tap ungive/media-control && brew install media-control, then restart Neo Island. Without it, Apple Music and Spotify are read with AppleScript (macOS asks once for permission).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }

        Section("Calendar") {
            Toggle("Show upcoming events", isOn: Binding(
                get: { state.calendar.isEnabled },
                set: { state.calendar.isEnabled = $0 }
            ))
            if state.calendar.isEnabled, state.calendar.access == .denied {
                Text("Calendar access was denied. Allow Neo Island in System Settings → Privacy & Security → Calendars.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text("The next event appears in the expanded island; one starting within 15 minutes takes over the closed island.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("File shelf") {
            Toggle("Show the file shelf", isOn: Binding(
                get: { state.shelf.isEnabled },
                set: { state.shelf.isEnabled = $0 }
            ))
            Text("Open the island and drop files or screenshots on the shelf to park and Quick Look preview them; drag them out later or send them with AirDrop. Regular files stay in place.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Clipboard history") {
            Toggle("Keep local clipboard history", isOn: Binding(
                get: { state.clipboard.isEnabled },
                set: { state.clipboard.isEnabled = $0 }
            ))
            Text("Stored locally on this Mac only: keeps recent copied text, images, and file references for quick re-copy or drag-out. Skips items marked sensitive (such as password managers) and never shows a popup when copying.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var backendLabel: String {
        switch nowPlaying.backend {
        case .mediaControl: return "media-control (all apps)"
        case .polling: return "Apple Music / Spotify"
        case .off: return "Off"
        }
    }
}
