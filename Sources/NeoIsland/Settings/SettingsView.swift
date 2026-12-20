// Layout follows open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/SettingsView.swift (tabbed panes) — GPL-3.0,
// see LICENSE.

import SwiftUI

/// Root of the Settings window. One General pane for now; later panes
/// (per-activity options that outgrow `ActivitiesSettingsSection`) slot in
/// as extra tabs.
struct SettingsView: View {
    let state: IslandState

    var body: some View {
        TabView {
            GeneralSettingsPane(state: state)
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(width: 460)
        .frame(minHeight: 420)
    }
}
