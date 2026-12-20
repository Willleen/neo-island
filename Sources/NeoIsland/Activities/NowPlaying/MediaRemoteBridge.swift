// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (MediaRemoteBridge) — GPL-3.0, see LICENSE.

import Foundation

// MARK: - MediaRemote (private framework)

@MainActor
enum MediaRemoteBridge {
    enum Command: Int {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
        case nextTrack = 4
        case previousTrack = 5
    }

    private typealias GetNowPlayingInfoFunction =
        @convention(c) (DispatchQueue, @escaping @convention(block) (NSDictionary?) -> Void) -> Void
    private typealias SendCommandFunction = @convention(c) (Int, AnyObject?) -> Void

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",
        RTLD_LAZY
    )

    /// Calls back on the main queue with the current info, or nil. On macOS
    /// 15.4+ this usually reports nothing for unentitled apps.
    static func fetch(_ completion: @escaping @MainActor @Sendable (NowPlayingInfo?) -> Void) {
        guard let handle = Self.handle, let symbol = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") else {
            completion(nil)
            return
        }
        let function = unsafeBitCast(symbol, to: GetNowPlayingInfoFunction.self)
        // @Sendable keeps the block nonisolated; it runs on the main queue.
        function(DispatchQueue.main) { @Sendable dictionary in
            let info = (dictionary as? [String: Any]).flatMap {
                NowPlayingParser.parseMediaRemote($0, now: Date())
            }
            MainActor.assumeIsolated {
                completion(info)
            }
        }
    }

    @discardableResult
    static func send(_ command: Command) -> Bool {
        guard let handle = Self.handle, let symbol = dlsym(handle, "MRMediaRemoteSendCommand") else { return false }
        let function = unsafeBitCast(symbol, to: SendCommandFunction.self)
        function(command.rawValue, nil)
        return true
    }
}

