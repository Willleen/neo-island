// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (NowPlayingAppleScript) — GPL-3.0, see LICENSE.

import AppKit

// MARK: - AppleScript fallback (Apple Music, Spotify)

@MainActor
enum NowPlayingAppleScript {
    static let musicBundleID = "com.apple.Music"
    static let spotifyBundleID = "com.spotify.client"

    private static let musicTrackSource = """
    if application id "com.apple.Music" is running then
        tell application id "com.apple.Music"
            if player state is stopped then return ""
            set sep to character id 31
            set t to current track
            return (name of t as text) & sep & (artist of t as text) & sep & (album of t as text) & sep & (duration of t as text) & sep & (player position as text) & sep & (player state as text)
        end tell
    end if
    return ""
    """

    private static let spotifyTrackSource = """
    if application id "com.spotify.client" is running then
        tell application id "com.spotify.client"
            if player state is stopped then return ""
            set sep to character id 31
            set t to current track
            return (name of t as text) & sep & (artist of t as text) & sep & (album of t as text) & sep & (duration of t as text) & sep & (player position as text) & sep & (player state as text) & sep & (artwork url of t as text)
        end tell
    end if
    return ""
    """

    private static let musicArtworkSource = """
    tell application id "com.apple.Music" to get raw data of artwork 1 of current track
    """

    private static var compiled: [String: NSAppleScript] = [:]

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    static func fetchMusic(now: Date) -> NowPlayingInfo? {
        guard isRunning(musicBundleID),
              let output = run(musicTrackSource)?.stringValue else { return nil }
        return NowPlayingParser.parseScriptOutput(output, source: .music, durationInMilliseconds: false, now: now)
    }

    static func fetchSpotify(now: Date) -> NowPlayingInfo? {
        guard isRunning(spotifyBundleID),
              let output = run(spotifyTrackSource)?.stringValue else { return nil }
        return NowPlayingParser.parseScriptOutput(output, source: .spotify, durationInMilliseconds: true, now: now)
    }

    static func fetchMusicArtwork() -> Data? {
        guard isRunning(musicBundleID) else { return nil }
        let data = run(musicArtworkSource)?.data
        return data?.isEmpty == false ? data : nil
    }

    static func send(_ command: MediaRemoteBridge.Command, to source: NowPlayingInfo.Source) {
        let bundleID: String
        switch source {
        case .music: bundleID = musicBundleID
        case .spotify: bundleID = spotifyBundleID
        case .system: return
        }
        guard isRunning(bundleID) else { return }
        let verb: String
        switch command {
        case .play: verb = "play"
        case .pause: verb = "pause"
        case .togglePlayPause: verb = "playpause"
        case .nextTrack: verb = "next track"
        case .previousTrack: verb = "previous track"
        }
        _ = run("tell application id \"\(bundleID)\" to \(verb)")
    }

    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = compiled[source] {
            script = cached
        } else {
            guard let created = NSAppleScript(source: source) else { return nil }
            compiled[source] = created
            script = created
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}

