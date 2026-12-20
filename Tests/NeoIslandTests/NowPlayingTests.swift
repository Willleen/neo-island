// Ported from open-island (https://github.com/Willleen/open-island),
// Tests/OpenIslandAppTests/NowPlayingAndLockScreenTests.swift
// (NowPlayingParserTests) — GPL-3.0, see LICENSE. The lock-screen tests
// are left out: neo-island has no LockScreenMonitor.

import AppKit
import Foundation
import Testing
@testable import NeoIsland

struct NowPlayingParserTests {
    private let now = Date(timeIntervalSinceReferenceDate: 500_000)
    private let sep = String(NowPlayingParser.separator)

    @Test
    func parsesAppleMusicOutput() {
        let output = ["Song", "Artist", "Album", "215,5", "12.25", "playing"].joined(separator: sep)
        let info = NowPlayingParser.parseScriptOutput(output, source: .music, durationInMilliseconds: false, now: now)
        #expect(info?.title == "Song")
        #expect(info?.artist == "Artist")
        #expect(info?.duration == 215.5)
        #expect(info?.elapsed == 12.25)
        #expect(info?.isPlaying == true)
        #expect(info?.source == .music)
    }

    @Test
    func parsesSpotifyMillisecondsAndArtwork() {
        let output = ["Song", "Artist", "Album", "200000", "3", "paused", "https://i.scdn.co/image/abc"].joined(separator: sep)
        let info = NowPlayingParser.parseScriptOutput(output, source: .spotify, durationInMilliseconds: true, now: now)
        #expect(info?.duration == 200)
        #expect(info?.isPlaying == false)
        #expect(info?.artworkURL?.absoluteString == "https://i.scdn.co/image/abc")
    }

    @Test
    func rejectsEmptyOrStopped() {
        #expect(NowPlayingParser.parseScriptOutput("", source: .music, durationInMilliseconds: false, now: now) == nil)
        let stopped = ["Song", "A", "B", "1", "0", "stopped"].joined(separator: sep)
        #expect(NowPlayingParser.parseScriptOutput(stopped, source: .music, durationInMilliseconds: false, now: now) == nil)
    }

    @Test
    func extrapolatesElapsedWhilePlaying() {
        let info = NowPlayingInfo(
            source: .system, title: "T", isPlaying: true,
            duration: 100, elapsed: 10, elapsedSampledAt: now
        )
        #expect(info.elapsed(at: now + 5) == 15)
        #expect(info.elapsed(at: now + 500) == 100)
        #expect(info.progress(at: now + 40) == 0.5)

        let paused = info.togglingPlayback(at: now + 5)
        #expect(paused.isPlaying == false)
        #expect(paused.elapsed(at: now + 60) == 15)
    }

    @Test
    func mergesMediaControlDiffs() throws {
        let full = try JSONDecoder().decode(MediaControlUpdate.self, from: Data("""
        {"type":"data","diff":false,"payload":{"title":"Song","artist":"Artist","playing":true,"duration":180,"elapsedTime":30,"bundleIdentifier":"com.apple.Safari","artworkData":"AAEC"}}
        """.utf8))
        let first = NowPlayingParser.applyStreamUpdate(full, to: nil, now: now)
        #expect(first?.title == "Song")
        #expect(first?.bundleIdentifier == "com.apple.Safari")
        #expect(first?.artworkData == Data([0, 1, 2]))

        let diff = try JSONDecoder().decode(MediaControlUpdate.self, from: Data("""
        {"type":"data","diff":true,"payload":{"playing":false}}
        """.utf8))
        let second = NowPlayingParser.applyStreamUpdate(diff, to: first, now: now + 10)
        #expect(second?.title == "Song")
        #expect(second?.isPlaying == false)
        #expect(second?.elapsed == 40)
        #expect(second?.artworkData == Data([0, 1, 2]))

        let cleared = try JSONDecoder().decode(MediaControlUpdate.self, from: Data("""
        {"type":"data","diff":false,"payload":{}}
        """.utf8))
        #expect(NowPlayingParser.applyStreamUpdate(cleared, to: second, now: now) == nil)
    }

    @Test(arguments: [
        #"{"title":"Next Song"}"#,
        #"{"artist":"Different Artist"}"#,
        #"{"album":"Different Album"}"#,
        #"{"bundleIdentifier":"com.apple.Music"}"#,
    ])
    func trackOrPlayerChangeClearsOldArtwork(diff: String) throws {
        let original = NowPlayingInfo(
            source: .system, title: "Song", artist: "Artist", album: "Album",
            isPlaying: true, elapsedSampledAt: now,
            artworkData: Data([0, 1, 2]), bundleIdentifier: "com.apple.Safari"
        )
        let payload = try JSONDecoder().decode(MediaControlPayload.self, from: Data(diff.utf8))
        let update = MediaControlUpdate(diff: true, payload: payload)

        let next = try #require(NowPlayingParser.applyStreamUpdate(update, to: original, now: now + 1))
        #expect(next.artworkSource == nil)

        let artwork = MediaControlUpdate(diff: true, payload: MediaControlPayload(artworkData: "AwQF"))
        let updated = NowPlayingParser.applyStreamUpdate(artwork, to: next, now: now + 2)
        #expect(updated?.artworkSource == .inline(Data([3, 4, 5])))
    }

    @Test
    @MainActor
    func largeArtworkIsDownsampledWhenApplied() throws {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 2048, pixelsHigh: 1024,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32
        ))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let controller = NowPlayingController(
            defaults: UserDefaults(suiteName: "NowPlayingParserTests.\(UUID().uuidString)")!
        )
        controller.applyDebugTrack(NowPlayingInfo(
            source: .system, title: "Artwork test", isPlaying: true, elapsedSampledAt: now,
            artworkData: png
        ))
        let image = try #require(controller.artwork?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.width == 192)
        #expect(image.height == 96)
    }

    @Test
    func artworkIdentityTracksContentAndURL() {
        var info = NowPlayingInfo(
            source: .system, title: "Song", isPlaying: true, elapsedSampledAt: now,
            artworkData: Data([0, 1, 2])
        )
        let original = info.artworkSource
        info.artworkData = Data([3, 4, 5])
        #expect(info.artworkSource != original)

        info.source = .spotify
        info.artworkData = nil
        info.artworkURL = URL(string: "https://example.com/artwork-a")
        let oldURL = info.artworkSource
        info.artworkURL = URL(string: "https://example.com/artwork-b")
        #expect(info.artworkSource != oldURL)
    }

    @Test
    func formatsTrackTime() {
        #expect(NowPlayingInfo.formatTime(0) == "0:00")
        #expect(NowPlayingInfo.formatTime(75.9) == "1:15")
        #expect(NowPlayingInfo.formatTime(3725) == "1:02:05")
    }
}
