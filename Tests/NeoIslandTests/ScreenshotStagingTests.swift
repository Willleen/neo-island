import AppKit
import Foundation
import Testing
@testable import NeoIsland

@MainActor
struct ScreenshotStagingTests {
    private static func makeImageData(width: Int, height: Int, type: NSBitmapImageRep.FileType = .png) throws -> Data {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 32
        ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.systemTeal.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.representation(using: type, properties: [:]))
    }

    @Test
    func dragDetectionAcceptsFilesImagesAndScreenshotPromisesOnly() {
        #expect(IslandPanelController.canAcceptDrag(typeNames: [], hasFileURLs: true))
        #expect(IslandPanelController.canAcceptDrag(typeNames: ["public.png"], hasFileURLs: false))
        #expect(IslandPanelController.canAcceptDrag(typeNames: ["public.tiff"], hasFileURLs: false))
        #expect(IslandPanelController.canAcceptDrag(typeNames: ["com.apple.NSFilePromiseItemMetaData"], hasFileURLs: false))
        #expect(IslandPanelController.canAcceptDrag(typeNames: ["com.apple.pasteboard.promised-file-url"], hasFileURLs: false))
        #expect(!IslandPanelController.canAcceptDrag(typeNames: ["public.utf8-plain-text"], hasFileURLs: false))
        #expect(!IslandPanelController.canAcceptDrag(typeNames: [], hasFileURLs: false))
    }

    @Test
    func stagesInFlightScreenshotForThumbnailQuickLookAndDragOutThenCleansUp() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenshotStagingTests-\(UUID().uuidString)", isDirectory: true)
        let stagingDir = root.appendingPathComponent("Staged", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let defaults = isolatedDefaults()
        let shelf = ShelfStore(defaults: defaults, stagingDirectory: stagingDir)
        let state = IslandState(
            preferences: IslandPreferences(defaults: defaults),
            fullscreenHiding: FullscreenHidingController(defaults: defaults) { _ in false },
            nowPlaying: NowPlayingController(defaults: defaults),
            countdown: CountdownTimerController(defaults: defaults),
            calendar: CalendarActivityController(defaults: defaults),
            shelf: shelf,
            clipboard: ClipboardHistoryStore(
                defaults: defaults,
                storageDirectory: root.appendingPathComponent("Clip", isDirectory: true),
                readSnapshot: { ClipboardSnapshot(changeCount: 0, typeNames: [], fileURLs: [], imageData: nil, text: nil) },
                writeToPasteboard: { _, _ in 1 }
            )
        )
        shelf.isEnabled = true

        // Drop two in-flight TIFF/PNG screenshots at the exact same timestamp.
        let tiff = try Self.makeImageData(width: 120, height: 80, type: .tiff)
        let png = try Self.makeImageData(width: 90, height: 60, type: .png)
        let stamp = Date(timeIntervalSinceReferenceDate: 700_000_000)

        let staged = shelf.addStagedImages([tiff, png], now: stamp)
        #expect(staged.count == 2)
        #expect(staged[0].isManagedCopy && staged[1].isManagedCopy)
        #expect(staged[0].displayName.hasPrefix("Screenshot "))
        #expect(staged[0].displayName.hasSuffix(".png"))
        #expect(staged[0].displayName != staged[1].displayName)

        // Thumbnail renders, Quick Look resolves, and drag-out URL exists.
        #expect(shelf.thumbnail(for: staged[0]) != nil)
        let urls = shelf.availableURLs(for: shelf.items)
        #expect(urls.count == 2)
        let ql = try #require(ShelfQuickLookController.previewSelection(for: staged[1].url, in: urls))
        #expect(ql.index == 1)

        // No extra floating popup or transient toast is emitted.
        #expect(state.transientActivities.current == nil)

        // Removing a managed screenshot cleans up its staged file on disk.
        let firstURL = staged[0].url
        let secondURL = staged[1].url
        shelf.remove(staged[0])
        #expect(!FileManager.default.fileExists(atPath: firstURL.path))
        #expect(FileManager.default.fileExists(atPath: secondURL.path))

        shelf.removeAll()
        #expect(!FileManager.default.fileExists(atPath: secondURL.path))
    }

    @Test
    func regularScreenshotFileStaysInPlaceWhileEphemeralScreenshotIsStaged() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenshotRefTests-\(UUID().uuidString)", isDirectory: true)
        let stagingDir = root.appendingPathComponent("Staged", isDirectory: true)
        let ephemeralDir = root.appendingPathComponent("com.apple.screencaptureui", isDirectory: true)
        try FileManager.default.createDirectory(at: ephemeralDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let desktopShot = root.appendingPathComponent("DesktopShot.png")
        let ephemeralShot = ephemeralDir.appendingPathComponent("TempShot.png")
        let png = try Self.makeImageData(width: 64, height: 64)
        try png.write(to: desktopShot)
        try png.write(to: ephemeralShot)

        #expect(!ShelfStore.isEphemeralScreenshotURL(desktopShot))
        #expect(ShelfStore.isEphemeralScreenshotURL(ephemeralShot))

        let shelf = ShelfStore(defaults: isolatedDefaults(), stagingDirectory: stagingDir)
        shelf.add([desktopShot, ephemeralShot])
        #expect(shelf.items.count == 2)

        let regularItem = try #require(shelf.items.first { $0.displayName == "DesktopShot.png" })
        let stagedItem = try #require(shelf.items.first { $0.isManagedCopy })
        #expect(!regularItem.isManagedCopy)
        #expect(shelf.thumbnail(for: regularItem) != nil)
        #expect(shelf.thumbnail(for: stagedItem) != nil)

        // Even if macOS deletes the ephemeral source file, the staged copy survives.
        try FileManager.default.removeItem(at: ephemeralShot)
        #expect(shelf.availableURLs(for: [stagedItem]).count == 1)

        // Clearing shelf deletes the staged copy, NEVER the user's DesktopShot.png!
        let stagedPath = stagedItem.path
        shelf.removeAll()
        #expect(FileManager.default.fileExists(atPath: desktopShot.path))
        #expect(!FileManager.default.fileExists(atPath: stagedPath))
    }

    @Test
    func decodesLegacyShelfItemWithoutManagedFlag() throws {
        let legacyJSON = """
        {"id":"00000000-0000-0000-0000-000000000001","path":"/tmp/old.png","addedAt":0}
        """
        let item = try JSONDecoder().decode(ShelfItem.self, from: Data(legacyJSON.utf8))
        #expect(!item.isManagedCopy)
        #expect(item.isImage)
        #expect(item.displayName == "old.png")
    }

    @Test
    func airDropTemporaryScreenshotsDoNotPolluteShelfAndReAddingPreservesManagedFlag() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenshotReviewTests-\(UUID().uuidString)", isDirectory: true)
        let stagingDir = root.appendingPathComponent("Staged", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let png = try Self.makeImageData(width: 48, height: 36)
        let tempURLs = ShelfImageUtility.writeTemporaryScreenshots([png])
        defer {
            if let dir = tempURLs.first?.deletingLastPathComponent() {
                try? FileManager.default.removeItem(at: dir)
            }
        }
        #expect(tempURLs.count == 1)
        #expect(FileManager.default.fileExists(atPath: tempURLs[0].path))

        let shelf = ShelfStore(defaults: isolatedDefaults(), stagingDirectory: stagingDir)
        let staged = try #require(shelf.addStagedImages([png]).first)
        #expect(staged.isManagedCopy)

        // Re-adding the staged file URL preserves isManagedCopy so cleanup still removes it.
        shelf.add([staged.url])
        let updated = try #require(shelf.items.first)
        #expect(updated.isManagedCopy)
        shelf.removeAll()
        #expect(!FileManager.default.fileExists(atPath: staged.url.path))
    }
}
