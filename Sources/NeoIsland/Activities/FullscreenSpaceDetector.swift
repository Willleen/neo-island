// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Activities/FullscreenHiding.swift (FullscreenSpaceDetector)
// — GPL-3.0, see LICENSE.

import AppKit
import Foundation

/// Reads whether a display's current space is a full-screen space, through
/// SkyLight's managed display spaces (private, loaded at runtime; space type
/// 4 is a full-screen app). Returns false if the call is unavailable.
@MainActor
enum FullscreenSpaceDetector {
    private typealias MainConnectionFunction = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpacesFunction = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let fullscreenSpaceType = 4

    private static let mainConnection: MainConnectionFunction? = symbol("SLSMainConnectionID")
    private static let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFunction? = symbol("SLSCopyManagedDisplaySpaces")

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    static func isFullscreenSpace(on screen: NSScreen) -> Bool {
        guard let mainConnection, let copyManagedDisplaySpaces,
              let raw = copyManagedDisplaySpaces(mainConnection())?.takeRetainedValue(),
              let displays = raw as? [[String: Any]] else { return false }

        let screenUUID = uuidString(for: screen)
        let isPrimary = screen == NSScreen.screens.first
        let display = displays.first { entry in
            guard let identifier = entry["Display Identifier"] as? String else { return false }
            if let screenUUID, identifier.caseInsensitiveCompare(screenUUID) == .orderedSame { return true }
            return identifier == "Main" && isPrimary
        } ?? (displays.count == 1 ? displays.first : nil)

        guard let current = display?["Current Space"] as? [String: Any],
              let type = (current["type"] as? NSNumber)?.intValue else { return false }
        return type == fullscreenSpaceType
    }

    private static func uuidString(for screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
            return nil
        }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}
