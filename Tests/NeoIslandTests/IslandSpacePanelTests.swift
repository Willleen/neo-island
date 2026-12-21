import AppKit
import Testing
@testable import NeoIsland

@MainActor
struct IslandSpacePanelTests {
    private func makePanel() -> NotchPanel {
        _ = NSApplication.shared
        return NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: true)
    }

    @Test
    func panelBelongsToOneSpace() {
        let behavior = IslandSpacePanels.behavior
        #expect(behavior.contains(.managed))
        #expect(behavior.contains(.fullScreenAuxiliary))
        #expect(!behavior.contains(.canJoinAllSpaces))
        #expect(!behavior.contains(.moveToActiveSpace))
        #expect(!behavior.contains(.stationary))
    }

    @Test
    func separateWindowsAreReusedWhenReturningAndDeduplicatedOnMerge() {
        let panels = IslandSpacePanels()
        let first = panels.select(isHere: { _ in false }, create: makePanel)
        let second = panels.select(isHere: { _ in false }, create: makePanel)
        #expect(first !== second)
        #expect(first.ignoresMouseEvents)
        let back = panels.select(isHere: { $0 === first }, create: makePanel)
        #expect(back === first)
        let merged = panels.select(isHere: { _ in true }, create: makePanel)
        #expect(merged === first)
        let fresh = panels.select(isHere: { $0 === second }, create: makePanel)
        #expect(fresh !== second)
        panels.reset()
    }
}
