import SwiftUI
import Testing
@testable import NeoIsland

@MainActor
struct IslandPageRenderingTests {
    @Test
    func halfwayPreviewShowsOpposingHalvesAndCancellationRestoresOriginal() throws {
        _ = NSApplication.shared
        let state = makeIslandState()
        state.notchOpen(reason: .click)
        let panel = IslandPanelController(state: state)
        let width = IslandPageLayout.openedWidth(for: .activity, notchWidth: state.screenLayout.notchWidth)
        let height = state.screenLayout.closedHeight + IslandPageLayout.contentHeight(
            for: state, headerHeight: state.screenLayout.closedHeight
        )

        // Sum the alpha of each column so the check is independent of
        // localization, font rasterization and the desktop background.
        func columns() throws -> [CGFloat] {
            let content = IslandOpenedContent(state: state, width: width, height: height)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            return (0..<bitmap.pixelsWide).map { x in
                (0..<bitmap.pixelsHigh).reduce(CGFloat.zero) { sum, y in
                    sum + (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0)
                }
            }
        }

        let activity = try columns()
        panel.handleScroll(.init(phase: .began, deltaX: width / 2, deltaY: 0), at: .zero)
        let halfway = try columns()
        panel.handleScroll(.init(phase: .cancelled, deltaX: 0, deltaY: 0), at: .zero)
        #expect(try columns() == activity)
        state.handleNotchSwipe(.right)
        let widgets = try columns()
        let half = activity.count / 2
        let expected = Array(widgets.suffix(half)) + Array(activity.prefix(half))
        #expect(halfway.prefix(half).reduce(0, +) > 1)
        #expect(halfway.suffix(half).reduce(0, +) > 1)
        let error = zip(halfway, expected).reduce(CGFloat.zero) { $0 + abs($1.0 - $1.1) }
        #expect(error < 0.05 * expected.reduce(0, +))
    }
}
