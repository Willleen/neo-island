// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/AppModel+Activities.swift (islandClosedActivity,
// showsNowPlayingCard, hasMainActivity, showsMusicHero, resetIslandPage,
// moveIslandPage) — GPL-3.0, see LICENSE. Agent sessions, the timer,
// calendar, battery and shelf are left out.

import Foundation

/// Live activities (now playing, …) and the opened island's pages. Kept in
/// its own file so activity code stays separate from the core state.
extension IslandState {
    /// The activity that currently owns the closed island, or nil for the
    /// usual idle bars.
    func islandClosedActivity() -> IslandCompactActivity? {
        IslandActivityResolver.closedActivity(
            nowPlaying: nowPlaying.isEnabled ? nowPlaying.info : nil,
            nowPlayingArtwork: nowPlaying.artwork,
            transient: transientActivities.current
        )
    }

    /// The now-playing card shows whenever something is loaded, playing or
    /// paused, so it can be resumed from the island.
    var showsNowPlayingCard: Bool {
        nowPlaying.isEnabled && nowPlaying.info != nil
    }

    // MARK: - Opened island pages

    /// Something for the activity page: music.
    var hasMainActivity: Bool {
        showsNowPlayingCard
    }

    var showsMusicHero: Bool {
        showsNowPlayingCard
    }

    /// Route an opening to the activity the closed island was showing.
    func resetIslandPage() {
        pendingPage = nil
        let kind = islandClosedActivity()?.kind
        if kind == .calendar || kind == .battery {
            page = .widgets
        } else {
            // Music (or the empty activity page: with no sessions page, the
            // widgets page has nothing to show yet).
            page = .activity
        }
    }

    func canMoveIslandPage(by delta: Int) -> Bool {
        let current = pendingPage ?? page
        let next = min(IslandPage.allCases.count - 1, max(0, current.rawValue + delta))
        return next != current.rawValue
    }

    /// SwiftUI animates an outgoing page with the transition it had on its
    /// last render, so a turn that reverses direction must first re-render
    /// the current page with the new direction, then change the page a
    /// couple of frames later. Otherwise the old page flies off the wrong way.
    func moveIslandPage(by delta: Int) {
        let current = pendingPage ?? page
        let next = min(IslandPage.allCases.count - 1, max(0, current.rawValue + delta))
        guard let target = IslandPage(rawValue: next), target != current else { return }
        let direction = delta > 0 ? 1 : -1

        guard direction != pageMoveDirection || pendingPage != nil else {
            page = target
            return
        }
        pageMoveDirection = direction
        pendingPage = target
        // A plain `async` can run before SwiftUI commits the re-render, so
        // wait about two frames.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self, let pending = self.pendingPage else { return }
            self.pendingPage = nil
            self.page = pending
        }
    }
}
