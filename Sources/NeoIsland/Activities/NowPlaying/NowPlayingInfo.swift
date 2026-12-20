// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (NowPlayingInfo and the source notes) — GPL-3.0, see LICENSE.

import Foundation

// Now-playing activity.
//
// Sources, best first:
// 1. `media-control stream` (https://github.com/ungive/media-control, BSD-3),
//    if installed with Homebrew. Since macOS 15.4 only Apple-entitled
//    processes can read MediaRemote; media-control works around that the
//    same way boring.notch's bundled mediaremote-adapter does, and covers
//    every app (browsers, Podcasts, …).
// 2. MediaRemote read directly (works on macOS before 15.4).
// 3. AppleScript for Apple Music and Spotify, only while they are running.
//
// Playback commands go through MediaRemote's MRMediaRemoteSendCommand,
// which still works for third-party apps (boring.notch relies on it too),
// or AppleScript for the Music / Spotify fallbacks.

/// One snapshot of what is playing.
struct NowPlayingInfo: Equatable, Sendable {
    enum Source: String, Equatable, Sendable {
        case system
        case music
        case spotify
    }

    var source: Source
    var title: String
    var artist: String = ""
    var album: String = ""
    var isPlaying: Bool
    var duration: TimeInterval?
    /// Elapsed time as of `elapsedSampledAt`.
    var elapsed: TimeInterval?
    var elapsedSampledAt: Date
    var artworkData: Data?
    var artworkURL: URL?
    var bundleIdentifier: String?

    /// Track identity, ignoring position and play state.
    var trackKey: String {
        "\(source.rawValue)|\(title)|\(artist)|\(album)"
    }

    enum ArtworkSource: Equatable {
        case inline(Data)
        case music(trackKey: String)
        case remote(URL)
    }

    var artworkSource: ArtworkSource? {
        if let artworkData { return .inline(artworkData) }
        switch source {
        case .system: return nil
        case .music: return .music(trackKey: trackKey)
        case .spotify: return artworkURL.map(ArtworkSource.remote)
        }
    }

    /// Elapsed time extrapolated to `now` while playing.
    func elapsed(at now: Date) -> TimeInterval? {
        guard let elapsed else { return nil }
        var value = elapsed
        if isPlaying {
            value += now.timeIntervalSince(elapsedSampledAt)
        }
        value = max(0, value)
        if let duration, duration > 0 {
            value = min(value, duration)
        }
        return value
    }

    func progress(at now: Date) -> Double? {
        guard let duration, duration > 0, let elapsed = elapsed(at: now) else { return nil }
        return min(1, max(0, elapsed / duration))
    }

    /// Optimistic local state right after the user presses play/pause.
    func togglingPlayback(at now: Date) -> NowPlayingInfo {
        var next = self
        next.elapsed = elapsed(at: now)
        next.elapsedSampledAt = now
        next.isPlaying.toggle()
        return next
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

