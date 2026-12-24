import AppKit
import Foundation
import UniformTypeIdentifiers

/// Files and/or in-memory image payloads extracted from a drop session
/// (regular Finder files, Desktop screenshots, or in-flight macOS screenshot
/// floating-thumbnail drags).
struct ShelfDropPayload: Equatable, Sendable {
    var fileURLs: [URL] = []
    var imageDatas: [Data] = []

    var isEmpty: Bool { fileURLs.isEmpty && imageDatas.isEmpty }
}

/// Loads dropped `NSItemProvider`s into a `ShelfDropPayload` on the main actor.
/// Prefers file URLs when present (so user files stay in place by reference),
/// and falls back to file representations or raw PNG/TIFF data for in-flight
/// screenshot thumbnails and browser/Preview image drags.
enum ShelfDropLoader {
    static let acceptedTypes: [UTType] = [.fileURL, .image, .png, .tiff]

    static func load(
        from providers: [NSItemProvider],
        completion: @escaping @MainActor @Sendable (ShelfDropPayload) -> Void
    ) {
        let group = DispatchGroup()
        let collector = DropPayloadCollector()

        for provider in providers {
            let boxed = UncheckedItemProvider(value: provider)
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, url.isFileURL, FileManager.default.fileExists(atPath: url.path) {
                        collector.appendURL(url)
                        group.leave()
                        return
                    }
                    if let imageType = Self.preferredImageType(for: boxed.value) {
                        Self.loadImage(from: boxed, type: imageType, into: collector, group: group)
                        return
                    }
                    group.leave()
                }
            } else if let imageType = preferredImageType(for: provider) {
                group.enter()
                Self.loadImage(from: boxed, type: imageType, into: collector, group: group)
            }
        }

        group.notify(queue: .main) {
            let payload = collector.payload
            MainActor.assumeIsolated {
                completion(payload)
            }
        }
    }

    private static func loadImage(
        from boxed: UncheckedItemProvider,
        type: UTType,
        into collector: DropPayloadCollector,
        group: DispatchGroup
    ) {
        boxed.value.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
            if let url, let data = try? Data(contentsOf: url), !data.isEmpty {
                collector.appendImageData(data)
                group.leave()
                return
            }
            boxed.value.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                if let data, !data.isEmpty {
                    collector.appendImageData(data)
                }
                group.leave()
            }
        }
    }

    private static func preferredImageType(for provider: NSItemProvider) -> UTType? {
        for type in [UTType.png, UTType.tiff, UTType.image] {
            if provider.hasItemConformingToTypeIdentifier(type.identifier) {
                return type
            }
        }
        return nil
    }
}

private struct UncheckedItemProvider: @unchecked Sendable {
    let value: NSItemProvider
}

private final class DropPayloadCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var fileURLs: [URL] = []
    private var imageDatas: [Data] = []

    func appendURL(_ url: URL) {
        lock.lock()
        fileURLs.append(url)
        lock.unlock()
    }

    func appendImageData(_ data: Data) {
        lock.lock()
        imageDatas.append(data)
        lock.unlock()
    }

    var payload: ShelfDropPayload {
        lock.lock()
        defer { lock.unlock() }
        return ShelfDropPayload(fileURLs: fileURLs, imageDatas: imageDatas)
    }
}
