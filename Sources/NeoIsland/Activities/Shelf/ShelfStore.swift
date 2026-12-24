// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/ShelfActivity.swift — GPL-3.0, see LICENSE.

import AppKit
import Foundation
import Observation

/// Temporary file and screenshot shelf ("文件暂存架"): drop files or
/// screenshots on the opened island, preview with Quick Look, drag them out
/// directly to target apps, or send them with AirDrop. Regular files stay
/// where they are; only ephemeral/in-memory dropped screenshots are staged as
/// managed local PNGs and cleaned up on removal.
@MainActor
@Observable
final class ShelfStore {
    static let enabledDefaultsKey = "activity.shelf.enabled"
    static let itemsDefaultsKey = "activity.shelf.items"
    static let maximumItems = 24

    private(set) var unavailable: Set<UUID> = []
    private(set) var items: [ShelfItem] = []

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
        }
    }

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let stagingDirectory: URL
    @ObservationIgnored
    private var thumbnailCache: [UUID: NSImage] = [:]

    static var defaultStagingDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("NeoIsland", isDirectory: true)
            .appendingPathComponent("StagedScreenshots", isDirectory: true)
    }

    init(
        defaults: UserDefaults = .standard,
        stagingDirectory: URL = ShelfStore.defaultStagingDirectory
    ) {
        self.defaults = defaults
        self.stagingDirectory = stagingDirectory
        defaults.register(defaults: [Self.enabledDefaultsKey: false])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
        if let data = defaults.data(forKey: Self.itemsDefaultsKey),
           let stored = try? JSONDecoder().decode([ShelfItem].self, from: data) {
            items = stored
            refreshAvailability()
        }
    }

    func add(_ urls: [URL], now: Date = Date()) {
        refreshAvailability()
        var next = items
        for url in urls where url.isFileURL {
            if Self.isEphemeralScreenshotURL(url), let data = try? Data(contentsOf: url) {
                if let staged = stageImageEntry(data, now: now) {
                    next.append(staged)
                }
                continue
            }
            let standardizedURL = url.standardizedFileURL
            let resolvedPath = standardizedURL.resolvingSymlinksInPath().path
            var wasManaged = false
            next.removeAll { existing in
                let matches = existing.url.resolvingSymlinksInPath().path == resolvedPath
                if matches {
                    wasManaged = wasManaged || existing.isManagedCopy
                    thumbnailCache.removeValue(forKey: existing.id)
                }
                return matches
            }
            next.append(ShelfItem(
                id: UUID(),
                path: standardizedURL.path,
                addedAt: now,
                bookmark: try? standardizedURL.bookmarkData(),
                isManagedCopy: wasManaged
            ))
        }
        trimAndApply(next)
    }

    /// Stages dropped in-memory screenshots/images as local PNG files so they
    /// survive thumbnail dismissal, support Quick Look, and drag natively to
    /// any target application.
    @discardableResult
    func addStagedImages(_ imageDatas: [Data], now: Date = Date()) -> [ShelfItem] {
        guard !imageDatas.isEmpty else { return [] }
        refreshAvailability()
        var next = items
        var added: [ShelfItem] = []
        for data in imageDatas {
            if let entry = stageImageEntry(data, now: now) {
                next.append(entry)
                added.append(entry)
            }
        }
        trimAndApply(next)
        return added
    }

    func add(payload: ShelfDropPayload, now: Date = Date()) {
        if !payload.fileURLs.isEmpty {
            add(payload.fileURLs, now: now)
        }
        if !payload.imageDatas.isEmpty {
            addStagedImages(payload.imageDatas, now: now)
        }
    }

    func remove(_ item: ShelfItem) {
        deleteManagedFileIfNeeded(item)
        thumbnailCache.removeValue(forKey: item.id)
        setItems(items.filter { $0.id != item.id })
    }

    func removeAll() {
        for item in items {
            deleteManagedFileIfNeeded(item)
        }
        thumbnailCache.removeAll()
        setItems([])
    }

    func thumbnail(for item: ShelfItem) -> NSImage? {
        guard item.isImage, !unavailable.contains(item.id) else { return nil }
        if let cached = thumbnailCache[item.id] { return cached }
        guard let image = ShelfImageUtility.thumbnail(at: item.url, maxPixelSize: 96) else {
            return nil
        }
        thumbnailCache[item.id] = image
        return image
    }

    /// Resolve bookmarks without mounting offline volumes or prompting. Older
    /// records gain a bookmark the first time their file is available.
    func refreshAvailability() {
        var missing = Set<UUID>()
        let updated = items.map { item in
            var entry = item
            var stale = false
            let resolved = item.bookmark.flatMap {
                try? URL(resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting],
                         relativeTo: nil, bookmarkDataIsStale: &stale)
            }
            let url = resolved ?? item.url
            guard FileManager.default.fileExists(atPath: url.path) else {
                missing.insert(item.id)
                thumbnailCache.removeValue(forKey: item.id)
                return entry
            }
            entry.path = url.path
            if stale || entry.bookmark == nil {
                entry.bookmark = (try? url.bookmarkData()) ?? entry.bookmark
            }
            return entry
        }
        if unavailable != missing { unavailable = missing }
        setItems(updated)
    }

    func availableURLs(for selection: [ShelfItem]) -> [URL] {
        refreshAvailability()
        let ids = Set(selection.map(\.id))
        return items.filter { ids.contains($0.id) && !unavailable.contains($0.id) }.map(\.url)
    }

    func airDrop(_ items: [ShelfItem]) {
        let urls = availableURLs(for: items)
        guard !urls.isEmpty, urls.count == items.count,
              let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: urls)
    }

    func reveal(_ item: ShelfItem) {
        let urls = availableURLs(for: [item])
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    // MARK: - Staging helpers

    /// Detects macOS's transient screencapture temp directory where floating
    /// thumbnails live briefly before disappearing.
    nonisolated static func isEphemeralScreenshotURL(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path.lowercased()
        return path.contains("com.apple.screencaptureui") || path.contains("/screencaptureui/")
    }

    private func stageImageEntry(_ rawData: Data, now: Date) -> ShelfItem? {
        guard let encoded = ShelfImageUtility.encodePNG(from: rawData) else { return nil }
        do {
            try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
            let destination = uniqueStagingURL(for: now)
            try encoded.pngData.write(to: destination, options: .atomic)
            return ShelfItem(
                id: UUID(),
                path: destination.path,
                addedAt: now,
                bookmark: try? destination.bookmarkData(),
                isManagedCopy: true
            )
        } catch {
            return nil
        }
    }

    private func uniqueStagingURL(for date: Date) -> URL {
        var suffix = 0
        while true {
            let candidate = stagingDirectory.appendingPathComponent(
                ShelfImageUtility.screenshotFilename(at: date, suffix: suffix)
            )
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            suffix += 1
        }
    }

    private func trimAndApply(_ next: [ShelfItem]) {
        var trimmed = next
        if trimmed.count > Self.maximumItems {
            let overflow = trimmed.count - Self.maximumItems
            for evicted in trimmed.prefix(overflow) {
                deleteManagedFileIfNeeded(evicted)
                thumbnailCache.removeValue(forKey: evicted.id)
            }
            trimmed.removeFirst(overflow)
        }
        setItems(trimmed)
    }

    private func deleteManagedFileIfNeeded(_ item: ShelfItem) {
        guard item.isManagedCopy else { return }
        try? FileManager.default.removeItem(at: item.url)
    }

    private func setItems(_ next: [ShelfItem]) {
        guard next != items else { return }
        items = next
        unavailable.formIntersection(next.map(\.id))
        if let data = try? JSONEncoder().encode(next) {
            defaults.set(data, forKey: Self.itemsDefaultsKey)
        }
    }
}
