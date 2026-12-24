// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/IslandActivity.swift — GPL-3.0, see
// LICENSE. Agent sessions and the unlock flourish are left out of the
// resolver.

import AppKit
import SwiftUI

/// A "live activity" that can take over the closed island, in the spirit of
/// the iPhone Dynamic Island: a symbol on the left wing and a short value on
/// the right wing. The idle bars stay the default content; an activity only
/// replaces them while it is live.
///
/// New activities (lock screen, …) add a `Kind` and a branch in
/// `IslandActivityResolver`.
struct IslandCompactActivity: Equatable {
    enum Kind: String, Equatable, Sendable {
        case timer
        case nowPlaying
        case calendar
        case notice
    }

    enum Content: Equatable {
        /// Live countdown. The view ticks it itself, so the model does not
        /// need to publish a change every second.
        case countdown(CountdownTimerState)
        case text(String)
        /// Animated level bars (music). Flat while paused.
        case equalizer(isPlaying: Bool)
        case symbol(String)
    }

    var kind: Kind
    var symbolName: String
    var tint: Color
    var content: Content
    /// Replaces the left-wing symbol when set (album artwork).
    var artwork: NSImage? = nil

    /// Estimated width of the right-wing value at 11pt monospaced, used by
    /// the pill's width math.
    var trailingWidth: CGFloat {
        switch content {
        case .countdown(let state):
            let sample = CountdownTimerState.format(state.remaining(at: .now) >= 3600 ? 3600 : 0)
            return CGFloat(sample.count) * 7.2 + 2
        case .text(let text):
            return text.reduce(CGFloat(2)) { width, character in
                width + (character.isASCII ? 7.3 : 11.5)
            }
        case .equalizer:
            return IslandCompactActivity.equalizerWidth
        case .symbol:
            return IslandCompactActivity.symbolWidth
        }
    }

    static let symbolWidth: CGFloat = 16
    static let equalizerWidth: CGFloat = 18
}

enum IslandActivityResolver {
    /// Picks the activity that should own the closed island, or nil to show
    /// the usual idle bars.
    ///
    /// Priority: short-lived indicators (volume, …) first, then a timer
    /// (finished alert, running or paused), then an event starting soon,
    /// then music that is playing. A paused track stays visible only during its grace period.
    static func closedActivity(
        timer: CountdownTimerState? = nil,
        timerEnabled: Bool = false,
        finishedLabel: String = TimerStrings.finished,
        nowPlaying: NowPlayingInfo? = nil,
        keepPausedTrack: Bool = false,
        nowPlayingArtwork: NSImage? = nil,
        transient: IslandCompactActivity? = nil,
        upcomingEvent: IslandCompactActivity? = nil
    ) -> IslandCompactActivity? {
        if let transient {
            return transient
        }

        if timerEnabled, let timer {
            return timerActivity(timer, finishedLabel: finishedLabel)
        }

        if let upcomingEvent {
            return upcomingEvent
        }

        if let nowPlaying, nowPlaying.isPlaying || keepPausedTrack {
            return IslandCompactActivity(
                kind: .nowPlaying,
                symbolName: "music.note",
                tint: IslandActivityPalette.music,
                content: .equalizer(isPlaying: nowPlaying.isPlaying),
                artwork: nowPlayingArtwork
            )
        }

        return nil
    }

    private static func timerActivity(
        _ timer: CountdownTimerState,
        finishedLabel: String
    ) -> IslandCompactActivity {
        switch timer.phase {
        case .running:
            return IslandCompactActivity(
                kind: .timer,
                symbolName: "timer",
                tint: IslandActivityPalette.timer,
                content: .countdown(timer)
            )
        case .paused:
            return IslandCompactActivity(
                kind: .timer,
                symbolName: "pause.fill",
                tint: IslandActivityPalette.timer.opacity(0.6),
                content: .countdown(timer)
            )
        case .finished:
            return IslandCompactActivity(
                kind: .timer,
                symbolName: "bell.fill",
                tint: IslandActivityPalette.timer,
                content: .text(finishedLabel)
            )
        }
    }
}

enum IslandActivityPalette {
    /// Same orange family as the iOS Clock timer.
    static let timer = Color(red: 1.0, green: 0.62, blue: 0.04)
    /// Level bars and accents for now playing.
    static let music = Color(red: 1.0, green: 0.36, blue: 0.45)
    static let calendar = Color(red: 1.0, green: 0.42, blue: 0.38)
    static let notice = Color.white
}
