// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/ActivitiesSettingsPane.swift (now playing
// section; the paused-grace stepper is left out until a view uses it) —
// GPL-3.0, see LICENSE.

import SwiftUI

/// Settings -> General -> Activities. Per-activity toggles (each live
/// activity that can take over the island).
struct ActivitiesSettingsSection: View {
    let state: IslandState

    private var nowPlaying: NowPlayingController { state.nowPlaying }

    var body: some View {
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
    }

    private var backendLabel: String {
        switch nowPlaying.backend {
        case .mediaControl: return "media-control (all apps)"
        case .polling: return "Apple Music / Spotify"
        case .off: return "Off"
        }
    }
}
