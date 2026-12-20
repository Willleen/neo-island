// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/NowPlaying.swift (MediaControlStream and LineBuffer) — GPL-3.0, see LICENSE.

import Foundation

// MARK: - media-control stream

/// Runs `media-control stream` and forwards each update to the main actor.
@MainActor
final class MediaControlStream {
    static let candidatePaths = [
        "/opt/homebrew/bin/media-control",
        "/usr/local/bin/media-control",
    ]

    static func executablePath() -> String? {
        candidatePaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var process: Process?
    private var onUpdate: (@MainActor (MediaControlUpdate) -> Void)?
    private var onExit: (@MainActor () -> Void)?

    var isRunning: Bool { process?.isRunning == true }

    func start(
        executable: String,
        onUpdate: @escaping @MainActor (MediaControlUpdate) -> Void,
        onExit: @escaping @MainActor () -> Void
    ) -> Bool {
        stop()
        self.onUpdate = onUpdate
        self.onExit = onExit

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["stream"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let buffer = LineBuffer()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            for line in buffer.append(chunk) {
                guard let update = try? JSONDecoder().decode(MediaControlUpdate.self, from: line) else { continue }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.onUpdate?(update)
                    }
                }
            }
        }
        process.terminationHandler = { [weak self] terminated in
            let terminatedID = ObjectIdentifier(terminated)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // Ignore a process we already replaced or stopped.
                    guard let self,
                          let current = self.process,
                          ObjectIdentifier(current) == terminatedID else { return }
                    self.process = nil
                    self.onExit?()
                }
            }
        }

        do {
            try process.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return false
        }
        self.process = process
        return true
    }

    func stop() {
        onExit = nil
        onUpdate = nil
        if let process, process.isRunning {
            process.terminate()
        }
        process = nil
    }
}

/// Splits a byte stream into newline-terminated lines. Only touched from
/// the pipe's readability handler, which FileHandle calls serially.
private final class LineBuffer: @unchecked Sendable {
    private var pending = Data()

    func append(_ chunk: Data) -> [Data] {
        pending.append(chunk)
        var lines: [Data] = []
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending[pending.startIndex..<newline]
            if !line.isEmpty {
                lines.append(Data(line))
            }
            pending = Data(pending[pending.index(after: newline)...])
        }
        return lines
    }
}

