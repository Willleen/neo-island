// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (NowPlayingController) — GPL-3.0, see LICENSE.

import AppKit
import Foundation
import ImageIO
import Observation

// MARK: - Controller

@MainActor
@Observable
final class NowPlayingController {
    static let enabledDefaultsKey = "activity.nowPlaying.enabled"
    static let pausedGraceDefaultsKey = "activity.nowPlaying.pausedGraceMinutes"
    static let pollInterval: TimeInterval = 2

    enum Backend: Equatable {
        case off
        case mediaControl
        case polling
    }

    private(set) var info: NowPlayingInfo?
    private(set) var artwork: NSImage?
    private(set) var backend: Backend = .off

    /// Paused for longer than `pausedGraceMinutes`: the music card shrinks
    /// to a small row in the opened island.
    private(set) var isPausedBeyondGrace = false

    /// How long paused music stays the main card. 0 shrinks it right away.
    var pausedGraceMinutes: Int {
        didSet {
            guard pausedGraceMinutes != oldValue else { return }
            defaults.set(pausedGraceMinutes, forKey: Self.pausedGraceDefaultsKey)
            restartGraceTimer()
        }
    }

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled {
                start()
            } else {
                stop()
            }
        }
    }

    /// Called when `info` appears or disappears (the panel height depends on it).
    @ObservationIgnored
    var onPresenceChange: (() -> Void)?

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let stream = MediaControlStream()
    @ObservationIgnored
    private var pollTask: Task<Void, Never>?
    @ObservationIgnored
    private var latestSystemInfo: NowPlayingInfo?
    @ObservationIgnored
    private var artworkSource: NowPlayingInfo.ArtworkSource?
    @ObservationIgnored
    private var artworkTask: Task<Void, Never>?
    @ObservationIgnored
    private var pausedSince: Date?
    @ObservationIgnored
    private var graceTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.enabledDefaultsKey: true, Self.pausedGraceDefaultsKey: 2])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
        self.pausedGraceMinutes = max(0, defaults.integer(forKey: Self.pausedGraceDefaultsKey))
    }

    /// Tracks how long the music has been paused.
    private func updatePauseState(isPaused: Bool, now: Date = Date()) {
        if isPaused {
            guard pausedSince == nil else { return }
            pausedSince = now
            restartGraceTimer()
        } else {
            pausedSince = nil
            graceTask?.cancel()
            graceTask = nil
            if isPausedBeyondGrace { isPausedBeyondGrace = false }
        }
    }

    private func restartGraceTimer() {
        graceTask?.cancel()
        graceTask = nil
        guard let pausedSince else {
            if isPausedBeyondGrace { isPausedBeyondGrace = false }
            return
        }
        let remaining = TimeInterval(pausedGraceMinutes * 60) - Date().timeIntervalSince(pausedSince)
        if remaining <= 0 {
            if !isPausedBeyondGrace { isPausedBeyondGrace = true }
            return
        }
        if isPausedBeyondGrace { isPausedBeyondGrace = false }
        graceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(remaining * 1000)))
            guard !Task.isCancelled else { return }
            self?.isPausedBeyondGrace = true
        }
    }

    func start() {
        guard isEnabled, backend == .off else { return }
        if let path = MediaControlStream.executablePath(),
           stream.start(
               executable: path,
               onUpdate: { [weak self] update in self?.handleStreamUpdate(update) },
               onExit: { [weak self] in self?.handleStreamExit() }
           ) {
            backend = .mediaControl
        } else {
            startPolling()
        }
    }

    func stop() {
        stream.stop()
        pollTask?.cancel()
        pollTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        backend = .off
        latestSystemInfo = nil
        apply(nil)
    }

    func applyDebugTrack(_ track: NowPlayingInfo?) {
        apply(track)
    }

    // MARK: Commands

    func togglePlayPause() {
        send(.togglePlayPause)
        if let info {
            apply(info.togglingPlayback(at: Date()))
        }
    }

    func nextTrack() { send(.nextTrack) }
    func previousTrack() { send(.previousTrack) }

    private func send(_ command: MediaRemoteBridge.Command) {
        guard backend != .off, let info else { return }
        switch info.source {
        case .system:
            MediaRemoteBridge.send(command)
        case .music, .spotify:
            NowPlayingAppleScript.send(command, to: info.source)
        }
        if backend == .polling {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                self?.pollOnce()
            }
        }
    }

    // MARK: media-control backend

    private func handleStreamUpdate(_ update: MediaControlUpdate) {
        guard backend == .mediaControl else { return }
        apply(NowPlayingParser.applyStreamUpdate(update, to: info, now: Date()))
    }

    private func handleStreamExit() {
        guard backend == .mediaControl else { return }
        backend = .off
        startPolling()
    }

    // MARK: Polling backend

    private func startPolling() {
        backend = .polling
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.pollOnce()
                try? await Task.sleep(for: .seconds(Self.pollInterval))
            }
        }
    }

    func pollOnce() {
        guard backend == .polling else { return }
        // Asynchronous; its result is used from the next poll on.
        MediaRemoteBridge.fetch { [weak self] systemInfo in
            self?.latestSystemInfo = systemInfo
        }
        let now = Date()
        let candidates = [
            latestSystemInfo,
            NowPlayingAppleScript.fetchMusic(now: now),
            NowPlayingAppleScript.fetchSpotify(now: now),
        ].compactMap { $0 }
        apply(candidates.first(where: \.isPlaying) ?? candidates.first)
    }

    // MARK: State

    private func apply(_ next: NowPlayingInfo?) {
        let hadInfo = info != nil
        let wasPlaying = info?.isPlaying == true
        if next != info {
            info = next
        }
        updateArtwork(for: next)
        updatePauseState(isPaused: next != nil && next?.isPlaying != true)
        // Playing vs paused switches the opened island's music-only layout.
        if hadInfo != (next != nil) || wasPlaying != (next?.isPlaying == true) {
            onPresenceChange?()
        }
    }

    /// Decode at the largest display size, allowing room for Retina and the zoom animation.
    private static func thumbnail(from data: Data) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(IslandPageLayout.heroArtSize * 3),
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return NSImage(data: data)
        }
        return NSImage(cgImage: image, size: .zero)
    }

    private func updateArtwork(for info: NowPlayingInfo?) {
        let source = info?.artworkSource
        guard source != artworkSource else { return }
        artworkSource = source
        artworkTask?.cancel()
        artworkTask = nil
        switch source {
        case .inline(let data):
            artwork = Self.thumbnail(from: data)
        case .music:
            artwork = NowPlayingAppleScript.fetchMusicArtwork().flatMap(Self.thumbnail(from:))
        case .remote(let url):
            artwork = nil
            artworkTask = Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      !Task.isCancelled else { return }
                self?.artwork = Self.thumbnail(from: data)
            }
        case nil:
            artwork = nil
        }
    }
}
