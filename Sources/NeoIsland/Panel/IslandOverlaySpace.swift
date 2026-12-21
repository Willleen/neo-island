import AppKit

/// A single overlay outside the moving desktop surfaces. The ordinary
/// all-Spaces flag can still produce a sliding copy on each desktop.
/// See also SketchyBar's sticky window technique (FelixKratz/SketchyBar).
@MainActor
final class IslandOverlaySpace {
    // Keep the island visible above Mission Control, outside its window grid.
    // The overlay Space keeps it pinned during horizontal swipes.
    static let behavior: NSWindow.CollectionBehavior = [
        .stationary, .canJoinAllApplications, .fullScreenAuxiliary,
        .fullScreenDisallowsTiling, .ignoresCycle,
    ]
    static let fallback = behavior.union(.canJoinAllSpaces)

    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> UInt64
    private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Void
    private typealias Attach = @convention(c) (Int32, UInt64, CFArray, Int32) -> Void
    private typealias Membership = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias Destroy = @convention(c) (Int32, UInt64) -> Void

    private static let library = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY
    )

    private static func symbol<T>(_ name: String) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    private let connection: Int32
    private let space: UInt64
    private let destroy: Destroy

    /// Only attach our own already ordered panel. Check actual membership
    /// because the private calls don't have stable return conventions.
    init?(panel: NSPanel) {
        guard panel.windowNumber > 0,
              let main: Connection = Self.symbol("SLSMainConnectionID"),
              let create: Create = Self.symbol("SLSSpaceCreate"),
              let setLevel: SetLevel = Self.symbol("SLSSpaceSetAbsoluteLevel"),
              let show: Show = Self.symbol("SLSShowSpaces"),
              let attach: Attach = Self.symbol("SLSSpaceAddWindowsAndRemoveFromSpaces"),
              let membership: Membership = Self.symbol("SLSCopySpacesForWindows"),
              let destroy: Destroy = Self.symbol("SLSSpaceDestroy") else { return nil }

        let connection = main()
        let space = create(connection, 1, 0)
        guard space != 0 else { return nil }
        guard setLevel(connection, space, 0) == 0 else {
            destroy(connection, space)
            return nil
        }
        show(connection, [NSNumber(value: space)] as CFArray)
        let windows = [NSNumber(value: panel.windowNumber)] as CFArray
        attach(connection, space, windows, 0x7)
        // Include overlay spaces (bit 3) as well as desktop Spaces.
        let ids = membership(connection, 0xF, windows)?.takeRetainedValue() as? [NSNumber]
        guard ids == [NSNumber(value: space)] else {
            destroy(connection, space)
            return nil
        }
        self.connection = connection
        self.space = space
        self.destroy = destroy
    }

    deinit { destroy(connection, space) }
}
