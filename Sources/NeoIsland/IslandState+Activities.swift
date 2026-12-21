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
        pagePreview = nil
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
        IslandPage(rawValue: page.rawValue + delta) != nil
    }

    func moveIslandPage(by delta: Int) {
        guard let target = IslandPage(rawValue: page.rawValue + delta) else { return }
        pagePreview = nil
        page = target
    }

    func previewPageTurn(travel: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        let position = CGFloat(page.rawValue) - travel / width
        pagePreview = min(CGFloat(IslandPage.allCases.count - 1), max(0, position))
    }
}
