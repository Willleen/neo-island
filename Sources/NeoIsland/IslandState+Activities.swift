// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/AppModel+Activities.swift (islandClosedActivity,
// showsNowPlayingCard, hasMainActivity, showsMusicHero, resetIslandPage,
// moveIslandPage) — GPL-3.0, see LICENSE. Agent sessions, battery and the
// sessions page are left out.

import Foundation

/// Live activities (now playing, …) and the opened island's pages. Kept in
/// its own file so activity code stays separate from the core state.
extension IslandState {
    /// The activity that currently owns the closed island, or nil for the
    /// usual idle bars.
    func islandClosedActivity() -> IslandCompactActivity? {
        IslandActivityResolver.closedActivity(
            timer: countdown.state,
            timerEnabled: countdown.isEnabled,
            finishedLabel: TimerStrings.finished,
            nowPlaying: nowPlaying.isEnabled ? nowPlaying.info : nil,
            keepPausedTrack: !nowPlaying.isPausedBeyondGrace,
            nowPlayingArtwork: nowPlaying.artwork,
            transient: transientActivities.current,
            upcomingEvent: upcomingEventActivity()
        )
    }

    /// The now-playing card shows whenever something is loaded, playing or
    /// paused, so it can be resumed from the island.
    var showsNowPlayingCard: Bool {
        nowPlaying.isEnabled && nowPlaying.info != nil
    }

    // MARK: - Opened island pages

    /// Something for the activity page: music or the Clock timer.
    var hasMainActivity: Bool {
        showsNowPlayingCard || showsTimerCard
    }

    var showsMusicHero: Bool {
        showsNowPlayingCard && !(openedOnTimer && showsTimerCard)
    }

    /// Route an opening to the activity the closed island was showing.
    func resetIslandPage() {
        pendingPage = nil
        let kind = islandClosedActivity()?.kind
        openedOnTimer = kind == .timer && showsTimerCard
        if kind == .calendar || kind == .battery {
            page = .widgets
        } else if hasMainActivity {
            page = .activity
        } else if showsCalendarCard || shelf.isEnabled {
            page = .widgets
        } else {
            // No sessions page here: the empty activity page.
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
