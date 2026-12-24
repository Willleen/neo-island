import AppKit
import Foundation
import Observation

/// Opt-in, local-only clipboard history for text, images, and file references.
/// Skips sensitive/concealed entries and never displays popups when copying.
@MainActor
@Observable
final class ClipboardHistoryStore {
    static let enabledDefaultsKey = "activity.clipboard.enabled"
    static let maximumItems = 30
    static let maxTextBytes = 100_000
    static let pollInterval: Duration = .milliseconds(500)

    private(set) var items: [ClipboardItem] = []

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled { start() } else { stop() }
        }
    }

    @ObservationIgnored
    private let defaults: UserDefaults
    @ObservationIgnored
    private let storageDirectory: URL
    @ObservationIgnored
    private let readSnapshot: @MainActor () -> ClipboardSnapshot
    @ObservationIgnored
    private let writeToPasteboard: @MainActor (ClipboardItem, URL?) -> Int?
    @ObservationIgnored
    private var pollTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastObservedChangeCount: Int?
    @ObservationIgnored
    private var thumbnailCache: [UUID: NSImage] = [:]

    private var historyFileURL: URL { storageDirectory.appendingPathComponent("history.json") }
    private var imagesDirectoryURL: URL { storageDirectory.appendingPathComponent("images", isDirectory: true) }

    static var defaultStorageDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("NeoIsland", isDirectory: true)
            .appendingPathComponent("ClipboardHistory", isDirectory: true)
    }

    init(
        defaults: UserDefaults = .standard,
        storageDirectory: URL = ClipboardHistoryStore.defaultStorageDirectory,
        readSnapshot: @escaping @MainActor () -> ClipboardSnapshot = { ClipboardSnapshot.from(.general) },
        writeToPasteboard: @escaping @MainActor (ClipboardItem, URL?) -> Int? = { ClipboardSnapshot.write($0, imageURL: $1) }
    ) {
        self.defaults = defaults
        self.storageDirectory = storageDirectory
        self.readSnapshot = readSnapshot
        self.writeToPasteboard = writeToPasteboard
        defaults.register(defaults: [Self.enabledDefaultsKey: false])
        self.isEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
        loadPersistedItems()
    }

    func start() {
        guard isEnabled, pollTask == nil else { return }
        // Baseline current pasteboard so enabling never scrapes older secrets.
        lastObservedChangeCount = readSnapshot().changeCount
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled else { return }
                self?.pollOnce()
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    func pollOnce(now: Date = Date()) {
        guard isEnabled else { return }
        let snapshot = readSnapshot()
        if let last = lastObservedChangeCount, snapshot.changeCount == last {
            return
        }
        lastObservedChangeCount = snapshot.changeCount
        ingest(snapshot, now: now)
    }

    /// Processes a pasteboard snapshot. Returns true when an item was recorded.
    @discardableResult
    func ingest(_ snapshot: ClipboardSnapshot, now: Date = Date()) -> Bool {
        guard !ClipboardSensitivity.isSensitive(typeNames: snapshot.typeNames) else {
            return false
        }

        if !snapshot.fileURLs.isEmpty {
            let paths = snapshot.fileURLs
                .filter(\.isFileURL)
                .map { $0.standardizedFileURL.path }
            guard !paths.isEmpty else { return false }
            insert(kind: .files(paths), now: now)
            return true
        }

        if let rawImage = snapshot.imageData,
           let encoded = ShelfImageUtility.encodePNG(from: rawImage) {
            let digest = ClipboardItem.sha256Hex(encoded.pngData)
            if let existing = items.first(where: { $0.dedupeKey == "image:\(digest)" }) {
                promote(existing, now: now)
                return true
            }
            let filename = "\(UUID().uuidString).png"
            guard writeImageFile(encoded.pngData, filename: filename) else { return false }
            insert(kind: .image(filename: filename, width: encoded.width, height: encoded.height, digest: digest), now: now)
            return true
        }

        if let text = snapshot.text {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            let bounded = ClipboardItem.truncateUTF8(text, maxBytes: Self.maxTextBytes)
            insert(kind: .text(bounded), now: now)
            return true
        }

        return false
    }

    /// Re-copies an entry back onto the pasteboard and bumps it to the front.
    @discardableResult
    func recopy(_ item: ClipboardItem, now: Date = Date()) -> Bool {
        let imageURL = imageURL(for: item)
        guard let nextChangeCount = writeToPasteboard(item, imageURL) else { return false }
        lastObservedChangeCount = nextChangeCount
        promote(item, now: now)
        return true
    }

    func remove(_ item: ClipboardItem) {
        deleteBackingFileIfNeeded(for: item)
        thumbnailCache.removeValue(forKey: item.id)
        setItems(items.filter { $0.id != item.id })
    }

    func removeAll() {
        for item in items {
            deleteBackingFileIfNeeded(for: item)
        }
        thumbnailCache.removeAll()
        try? FileManager.default.removeItem(at: imagesDirectoryURL)
        setItems([])
    }

    func imageURL(for item: ClipboardItem) -> URL? {
        guard case .image(let filename, _, _, _) = item.kind else { return nil }
        let url = imagesDirectoryURL.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func previewURL(for item: ClipboardItem) -> URL? {
        switch item.kind {
        case .text:
            return nil
        case .image:
            return imageURL(for: item)
        case .files:
            return item.fileURLs.first { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    func dragItemProvider(for item: ClipboardItem) -> NSItemProvider? {
        switch item.kind {
        case .text(let value):
            return NSItemProvider(object: value as NSString)
        case .image:
            guard let url = imageURL(for: item) else { return nil }
            return NSItemProvider(object: url as NSURL)
        case .files:
            guard let url = item.fileURLs.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
                return nil
            }
            return NSItemProvider(object: url as NSURL)
        }
    }

    func thumbnail(for item: ClipboardItem) -> NSImage? {
        guard let url = previewURL(for: item) else {
            thumbnailCache.removeValue(forKey: item.id)
            return nil
        }
        if let cached = thumbnailCache[item.id] { return cached }
        if case .files = item.kind, !ShelfImageUtility.isImageFile(url) {
            return nil
        }
        guard let image = ShelfImageUtility.thumbnail(at: url, maxPixelSize: 96) else {
            return nil
        }
        thumbnailCache[item.id] = image
        return image
    }

    // MARK: - Helpers

    private func insert(kind: ClipboardItem.Kind, now: Date) {
        let entry = ClipboardItem(id: UUID(), kind: kind, copiedAt: now)
        var next = items
        if let duplicateIndex = next.firstIndex(where: { $0.dedupeKey == entry.dedupeKey }) {
            let duplicate = next.remove(at: duplicateIndex)
            if duplicate.kind != entry.kind {
                deleteBackingFileIfNeeded(for: duplicate)
            }
            thumbnailCache.removeValue(forKey: duplicate.id)
        }
        next.insert(entry, at: 0)
        if next.count > Self.maximumItems {
            let evicted = next.suffix(from: Self.maximumItems)
            for old in evicted {
                deleteBackingFileIfNeeded(for: old)
                thumbnailCache.removeValue(forKey: old.id)
            }
            next = Array(next.prefix(Self.maximumItems))
        }
        setItems(next)
    }

    private func promote(_ item: ClipboardItem, now: Date) {
        var next = items
        guard let index = next.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = next.remove(at: index)
        updated.copiedAt = now
        next.insert(updated, at: 0)
        setItems(next)
    }

    private func setItems(_ next: [ClipboardItem]) {
        guard next != items else { return }
        items = next
        persistItems(next)
    }

    private func loadPersistedItems() {
        guard let data = try? Data(contentsOf: historyFileURL),
              let stored = try? JSONDecoder().decode([ClipboardItem].self, from: data) else {
            return
        }
        items = stored.filter { item in
            if case .image(let filename, _, _, _) = item.kind {
                return FileManager.default.fileExists(atPath: imagesDirectoryURL.appendingPathComponent(filename).path)
            }
            return true
        }
    }

    private func persistItems(_ list: [ClipboardItem]) {
        ensurePrivateDirectory(storageDirectory)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: historyFileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: historyFileURL.path)
        }
    }

    private func writeImageFile(_ pngData: Data, filename: String) -> Bool {
        do {
            ensurePrivateDirectory(storageDirectory)
            ensurePrivateDirectory(imagesDirectoryURL)
            let target = imagesDirectoryURL.appendingPathComponent(filename)
            try pngData.write(to: target, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
            return true
        } catch {
            return false
        }
    }

    private func ensurePrivateDirectory(_ directory: URL) {
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }

    private func deleteBackingFileIfNeeded(for item: ClipboardItem) {
        guard case .image(let filename, _, _, _) = item.kind else { return }
        try? FileManager.default.removeItem(at: imagesDirectoryURL.appendingPathComponent(filename))
    }
}
