// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (NowPlayingParser and the media-control JSON types) — GPL-3.0, see LICENSE.

import Foundation

// MARK: - Parsing (pure, tested)

enum NowPlayingParser {
    /// Field separator used by the AppleScript fallbacks (ASCII unit separator).
    static let separator: Character = "\u{1F}"

    /// Parses `name␟artist␟album␟duration␟position␟state[␟artworkURL]`.
    /// Spotify reports duration in milliseconds, Music in seconds.
    static func parseScriptOutput(
        _ output: String,
        source: NowPlayingInfo.Source,
        durationInMilliseconds: Bool,
        now: Date
    ) -> NowPlayingInfo? {
        let fields = output.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 6 else { return nil }
        let title = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let state = fields[5].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard state != "stopped" else { return nil }

        var duration = parseNumber(fields[3])
        if durationInMilliseconds, let value = duration {
            duration = value / 1000
        }
        var artworkURL: URL?
        if fields.count >= 7 {
            let urlString = fields[6].trimmingCharacters(in: .whitespacesAndNewlines)
            if !urlString.isEmpty {
                artworkURL = URL(string: urlString)
            }
        }

        return NowPlayingInfo(
            source: source,
            title: title,
            artist: fields[1].trimmingCharacters(in: .whitespacesAndNewlines),
            album: fields[2].trimmingCharacters(in: .whitespacesAndNewlines),
            isPlaying: state == "playing",
            duration: duration,
            elapsed: parseNumber(fields[4]),
            elapsedSampledAt: now,
            artworkURL: artworkURL
        )
    }

    /// AppleScript formats reals with the user's locale (e.g. `215,3`).
    static func parseNumber(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    /// Parses a `MRMediaRemoteGetNowPlayingInfo` dictionary.
    static func parseMediaRemote(_ dict: [String: Any], now: Date) -> NowPlayingInfo? {
        guard let title = dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String, !title.isEmpty else {
            return nil
        }
        let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
        let sampledAt = dict["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? now
        return NowPlayingInfo(
            source: .system,
            title: title,
            artist: dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? "",
            album: dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? "",
            isPlaying: rate > 0,
            duration: (dict["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue,
            elapsed: (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue,
            elapsedSampledAt: sampledAt,
            artworkData: dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
        )
    }

    /// Applies one `media-control stream` line. `diff` updates only carry
    /// changed fields, so missing ones are taken from `previous`.
    static func applyStreamUpdate(
        _ update: MediaControlUpdate,
        to previous: NowPlayingInfo?,
        now: Date
    ) -> NowPlayingInfo? {
        let payload = update.payload ?? MediaControlPayload()
        let isDiff = update.diff ?? false
        let base = isDiff ? previous : nil

        guard let title = payload.title ?? base?.title, !title.isEmpty else { return nil }

        let isPlaying = payload.playing ?? base?.isPlaying ?? false
        var elapsed: TimeInterval?
        var sampledAt = now
        if let reported = payload.elapsedTime {
            elapsed = reported
            if let stamp = payload.timestamp, let date = parseISODate(stamp) {
                sampledAt = date
            }
        } else if let base {
            elapsed = base.elapsed(at: now)
        }

        let artist = payload.artist ?? base?.artist ?? ""
        let album = payload.album ?? base?.album ?? ""
        let bundleIdentifier = payload.parentApplicationBundleIdentifier
            ?? payload.bundleIdentifier
            ?? base?.bundleIdentifier
        let artworkData: Data?
        if let encoded = payload.artworkData {
            artworkData = Data(base64Encoded: encoded.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if let base,
                  title == base.title,
                  base.artist.isEmpty || artist == base.artist,
                  base.album.isEmpty || album == base.album,
                  base.bundleIdentifier == nil || bundleIdentifier == base.bundleIdentifier {
            // Playback-only diffs carry no artwork. A new track or player
            // has to supply its own, possibly in a later diff.
            artworkData = base.artworkData
        } else {
            artworkData = nil
        }

        return NowPlayingInfo(
            source: .system,
            title: title,
            artist: artist,
            album: album,
            isPlaying: isPlaying,
            duration: payload.duration ?? base?.duration,
            elapsed: elapsed,
            elapsedSampledAt: sampledAt,
            artworkData: artworkData,
            bundleIdentifier: bundleIdentifier
        )
    }

    static func parseISODate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}

/// One JSON line from `media-control stream`. Unknown keys are ignored.
struct MediaControlUpdate: Decodable, Sendable {
    var type: String?
    var diff: Bool?
    var payload: MediaControlPayload?
}

struct MediaControlPayload: Decodable, Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var duration: Double?
    var elapsedTime: Double?
    var playing: Bool?
    var artworkData: String?
    var timestamp: String?
    var bundleIdentifier: String?
    var parentApplicationBundleIdentifier: String?
}

