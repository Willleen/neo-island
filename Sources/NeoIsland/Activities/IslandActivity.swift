// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/IslandActivity.swift — GPL-3.0, see
// LICENSE. Agent sessions, the timer, unlock and calendar sources are left
// out of the resolver; the countdown content case goes with the timer.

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
        case unlock
        case battery
        case bluetooth
        case volume
        case brightness
        case calendar
    }

    enum Content: Equatable {
        case text(String)
        /// Animated level bars (music). Flat while paused.
        case equalizer(isPlaying: Bool)
        case symbol(String)
        /// 0...1 level bar (volume, brightness).
        case level(Double)
    }

    var kind: Kind
    var symbolName: String
    var tint: Color
    var content: Content
    /// Pulses the symbol and value (e.g. a timer that just finished).
    var isAlerting: Bool = false
    /// Replaces the left-wing symbol when set (album artwork).
    var artwork: NSImage? = nil

    /// Estimated width of the right-wing value at 11pt monospaced, used by
    /// the pill's width math.
    var trailingWidth: CGFloat {
        switch content {
        case .text(let text):
            return text.reduce(CGFloat(2)) { width, character in
                width + (character.isASCII ? 7.3 : 11.5)
            }
        case .equalizer:
            return IslandCompactActivity.equalizerWidth
        case .symbol:
            return IslandCompactActivity.symbolWidth
        case .level:
            return IslandCompactActivity.levelWidth
        }
    }

    static let symbolWidth: CGFloat = 16
    static let equalizerWidth: CGFloat = 18
    static let levelWidth: CGFloat = 34
}

enum IslandActivityResolver {
    /// Picks the activity that should own the closed island, or nil to show
    /// the usual idle bars.
    ///
    /// Priority: short-lived indicators (volume, …) first, then music that
    /// is playing. Paused music does not take over the closed island, like
    /// on iPhone.
    static func closedActivity(
        nowPlaying: NowPlayingInfo? = nil,
        nowPlayingArtwork: NSImage? = nil,
        transient: IslandCompactActivity? = nil
    ) -> IslandCompactActivity? {
        if let transient {
            return transient
        }

        if let nowPlaying, nowPlaying.isPlaying {
            return IslandCompactActivity(
                kind: .nowPlaying,
                symbolName: "music.note",
                tint: IslandActivityPalette.music,
                content: .equalizer(isPlaying: true),
                artwork: nowPlayingArtwork
            )
        }

        return nil
    }
}

enum IslandActivityPalette {
    /// Same orange family as the iOS Clock timer.
    static let timer = Color(red: 1.0, green: 0.62, blue: 0.04)
    /// Level bars and accents for now playing.
    static let music = Color(red: 1.0, green: 0.36, blue: 0.45)
    static let charging = Color(red: 0.30, green: 0.85, blue: 0.39)
    static let lowBattery = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let bluetooth = Color(red: 0.35, green: 0.68, blue: 1.0)
    static let calendar = Color(red: 1.0, green: 0.42, blue: 0.38)
}
