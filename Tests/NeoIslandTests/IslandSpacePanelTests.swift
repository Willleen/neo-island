import AppKit
import Testing
@testable import NeoIsland

@MainActor
struct IslandSpacePanelTests {
    @Test
    func onlyFallbackJoinsDesktopSpaces() {
        for behavior in [IslandOverlaySpace.behavior, IslandOverlaySpace.fallback] {
            #expect(behavior.contains(.stationary))
            #expect(behavior.contains(.canJoinAllApplications))
            #expect(behavior.contains(.fullScreenDisallowsTiling))
            #expect(!behavior.contains(.transient))
            #expect(behavior.contains(.ignoresCycle))
            #expect(behavior.contains(.fullScreenAuxiliary))
            #expect(!behavior.contains(.managed))
            #expect(!behavior.contains(.moveToActiveSpace))
        }
        #expect(!IslandOverlaySpace.behavior.contains(.canJoinAllSpaces))
        #expect(IslandOverlaySpace.fallback.contains(.canJoinAllSpaces))
    }

    @Test
    func unallocatedPanelCannotCreateAnOverlay() {
        _ = NSApplication.shared
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        #expect(IslandOverlaySpace(panel: panel) == nil)
    }
}
