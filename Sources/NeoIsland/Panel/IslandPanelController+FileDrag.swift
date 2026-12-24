// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/OverlayPanelController.swift (detectFileDrag,
// isPointNearIslandForDrop) — GPL-3.0, see LICENSE.

import AppKit
import UniformTypeIdentifiers

extension IslandPanelController {
    nonisolated private static let acceptedImageAndPromiseTypes: Set<String> = [
        UTType.png.identifier,
        UTType.tiff.identifier,
        UTType.jpeg.identifier,
        UTType.heic.identifier,
        UTType.image.identifier,
        "com.apple.NSFilePromiseItemMetaData",
        "com.apple.pasteboard.promised-file-url",
        "com.apple.pasteboard.promised-file-content-type",
    ]

    /// True when a drag pasteboard carries files, promised files (such as the
    /// macOS floating screenshot thumbnail), or raw images.
    nonisolated static func canAcceptDrag(typeNames: [String], hasFileURLs: Bool) -> Bool {
        if hasFileURLs { return true }
        return typeNames.contains { Self.acceptedImageAndPromiseTypes.contains($0) }
    }

    /// Files or screenshots dragged from another app toward the notch open the
    /// island with AirDrop and shelf drop targets. Uses the drag pasteboard,
    /// so no Accessibility permission is needed.
    func detectFileDrag(at point: NSPoint) {
        guard !state.isFileDragActive else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragPasteboardBaseline else { return }
        guard isPointNearIslandForDrop(point) else { return }
        let hasFiles = pasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
        let typeNames = (pasteboard.types ?? []).map(\.rawValue)
        guard Self.canAcceptDrag(typeNames: typeNames, hasFileURLs: hasFiles) else { return }
        state.beginFileDrag()
    }

    /// The closed island plus a generous margin below it, so a drag aimed
    /// at the notch opens the island before the pointer is on it.
    func isPointNearIslandForDrop(_ point: NSPoint) -> Bool {
        if state.notchStatus == .opened {
            return isPointInExpandedArea(point)
        }
        let base = closedSurfaceRect() ?? notchRect
        let zone = NSRect(x: base.minX - 40, y: base.minY - 40, width: base.width + 80, height: base.height + 40)
        return Self.rectContainsIncludingEdges(zone, point: point)
    }
}
