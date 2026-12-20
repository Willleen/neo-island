// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/ShelfActivity.swift — GPL-3.0, see LICENSE.

import AppKit
import Foundation
import Observation

/// A file parked on the island's shelf.
struct ShelfItem: Equatable, Codable, Sendable, Identifiable {
    var id: UUID
    var path: String
    var addedAt: Date
    var bookmark: Data? = nil

    var url: URL { URL(fileURLWithPath: path) }
    var displayName: String { url.lastPathComponent }
}

/// Temporary file shelf ("文件暂存架"): drop files on the opened island,
/// drag them out later or send them with AirDrop. Only file references are stored;
/// files stay where they are. Inspired by boring.notch's shelf (GPL-3.0).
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

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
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
            let standardizedURL = url.standardizedFileURL
            let resolvedPath = standardizedURL.resolvingSymlinksInPath().path
            next.removeAll { $0.url.resolvingSymlinksInPath().path == resolvedPath }
            next.append(ShelfItem(id: UUID(), path: standardizedURL.path, addedAt: now,
                                  bookmark: try? standardizedURL.bookmarkData()))
        }
        if next.count > Self.maximumItems {
            next.removeFirst(next.count - Self.maximumItems)
        }
        setItems(next)
    }

    func remove(_ item: ShelfItem) {
        setItems(items.filter { $0.id != item.id })
    }

    func removeAll() {
        setItems([])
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

    private func setItems(_ next: [ShelfItem]) {
        guard next != items else { return }
        items = next
        unavailable.formIntersection(next.map(\.id))
        if let data = try? JSONEncoder().encode(next) {
            defaults.set(data, forKey: Self.itemsDefaultsKey)
        }
    }
}
