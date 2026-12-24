import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Native ImageIO utilities for encoding staged screenshots/clipboard images
/// to PNG and generating downsampled thumbnails without external dependencies.
enum ShelfImageUtility {
    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "webp", "gif", "tiff", "tif", "bmp", "icns",
    ]

    static func isImageFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) { return true }
        return UTType(filenameExtension: ext)?.conforms(to: .image) == true
    }

    /// Re-encodes any ImageIO-readable image blob (PNG, TIFF, JPEG, HEIC, …)
    /// into a clean PNG along with its pixel dimensions.
    static func encodePNG(from rawData: Data) -> (pngData: Data, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(rawData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let destinationData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            destinationData, UTType.png.identifier as CFString, 1, nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return (destinationData as Data, cgImage.width, cgImage.height)
    }

    /// Decodes a downsampled thumbnail from a local image file. Reads via Data
    /// and falls back to full decode if the image is smaller than `maxPixelSize`
    /// or ImageIO declines thumbnail generation.
    static func thumbnail(at url: URL, maxPixelSize: Int = 96) -> NSImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return thumbnail(from: data, maxPixelSize: maxPixelSize)
    }

    static func thumbnail(from data: Data, maxPixelSize: Int = 96) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return NSImage(data: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        if let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        return NSImage(data: data)
    }

    /// Formats a clean human-readable filename for staged screenshots.
    static func screenshotFilename(at date: Date, suffix: Int = 0) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let stamp = formatter.string(from: date)
        if suffix > 0 {
            return "Screenshot \(stamp)-\(suffix).png"
        }
        return "Screenshot \(stamp).png"
    }

    /// Materializes in-flight screenshot/image data into an ephemeral temp
    /// folder (used for direct AirDrop without adding items to the shelf).
    static func writeTemporaryScreenshots(_ imageDatas: [Data], now: Date = Date()) -> [URL] {
        guard !imageDatas.isEmpty else { return [] }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NeoIsland-AirDrop-\(UUID().uuidString)", isDirectory: true)
        var urls: [URL] = []
        for (index, raw) in imageDatas.enumerated() {
            guard let encoded = encodePNG(from: raw) else { continue }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(screenshotFilename(at: now, suffix: index))
                try encoded.pngData.write(to: destination, options: .atomic)
                urls.append(destination)
            } catch {
                continue
            }
        }
        return urls
    }
}
