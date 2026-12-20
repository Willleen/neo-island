// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/ActivitiesSettingsPane.swift (interaction
// section) — GPL-3.0, see LICENSE.

import SwiftUI

/// Settings -> General: how the island reacts, plus system integration.
struct GeneralSettingsPane: View {
    let state: IslandState

    private var preferences: IslandPreferences { state.preferences }

    var body: some View {
        Form {
            Section("Island") {
                Toggle("Open on hover", isOn: Binding(
                    get: { preferences.hoverOpens },
                    set: { preferences.hoverOpens = $0 }
                ))
                Toggle("Trackpad swipe gestures", isOn: Binding(
                    get: { preferences.swipeGesturesEnabled },
                    set: { preferences.swipeGesturesEnabled = $0 }
                ))
                Toggle("Hide over full-screen apps", isOn: Binding(
                    get: { state.fullscreenHiding.isEnabled },
                    set: { state.fullscreenHiding.isEnabled = $0 }
                ))
                LabeledContent("Pull strength") {
                    HStack(spacing: 8) {
                        Slider(
                            value: Binding(
                                get: { preferences.pullStrength },
                                set: { preferences.pullStrength = ($0 * 20).rounded() / 20 }
                            ),
                            in: IslandPreferences.pullStrengthRange
                        )
                        .frame(minWidth: 140)
                        Text(String(format: "%.2f×", preferences.pullStrength))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Text("Swipe down on the notch to open, right on the island to hide it, left on the notch to bring it back. Pull strength only changes how much the island stretches.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ActivitiesSettingsSection(state: state)

            Section("System") {
                LaunchAtLoginToggle()
                Text("Launch at login needs the packaged NeoIsland.app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
