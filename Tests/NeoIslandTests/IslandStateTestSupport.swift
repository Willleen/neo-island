// Test helpers for neo-island. Patterned on open-island's per-test
// UserDefaults suites (https://github.com/Willleen/open-island,
// Tests/OpenIslandAppTests) — GPL-3.0, see LICENSE.

import AppKit
import Foundation
@testable import NeoIsland

/// A throwaway UserDefaults suite so tests never read or write the real
/// preferences.
func isolatedDefaults(_ name: String = #function) -> UserDefaults {
    UserDefaults(suiteName: "NeoIslandTests.\(name).\(UUID().uuidString)")!
}

/// Full-screen state the test flips by hand.
@MainActor
final class FakeFullscreen {
    var isFullscreen = false
}

/// An `IslandState` whose controllers all use one (isolated) defaults suite
/// and whose full-screen detection is driven by `fullscreen`.
@MainActor
func makeIslandState(
    defaults: UserDefaults = isolatedDefaults(),
    fullscreen: FakeFullscreen = FakeFullscreen()
) -> IslandState {
    let clipboardDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("NeoIslandTests-Clipboard-\(UUID().uuidString)", isDirectory: true)
    let clipboard = ClipboardHistoryStore(
        defaults: defaults,
        storageDirectory: clipboardDir,
        readSnapshot: { ClipboardSnapshot(changeCount: 0, typeNames: [], fileURLs: [], imageData: nil, text: nil) },
        writeToPasteboard: { _, _ in 1 }
    )
    let shelfStagingDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("NeoIslandTests-Screenshots-\(UUID().uuidString)", isDirectory: true)
    return IslandState(
        preferences: IslandPreferences(defaults: defaults),
        fullscreenHiding: FullscreenHidingController(defaults: defaults) { _ in
            MainActor.assumeIsolated { fullscreen.isFullscreen }
        },
        nowPlaying: NowPlayingController(defaults: defaults),
        countdown: CountdownTimerController(defaults: defaults),
        calendar: CalendarActivityController(defaults: defaults),
        shelf: ShelfStore(defaults: defaults, stagingDirectory: shelfStagingDir),
        clipboard: clipboard
    )
}
