import SwiftUI

/// Settings -> General -> Activities. Per-activity toggles (each live
/// activity that can take over the island) are added here.
struct ActivitiesSettingsSection: View {
    let state: IslandState

    var body: some View {
        Section("Activities") {
            Text("Live activities will show their options here.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
