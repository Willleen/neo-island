// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandPanelView.swift (openedSurfaceContent,
// openedContent, islandPage, the file drop overlay; header buttons and the
// sessions page are left out) — GPL-3.0, see LICENSE.

import SwiftUI

/// Content of the opened island: the current page, switched with
/// two-finger left/right swipes. Pages start below the notch-height header,
/// except the music art, which reaches up into the lane left of the notch.
struct IslandOpenedContent: View {
    var state: IslandState
    var width: CGFloat
    var height: CGFloat

    private var headerHeight: CGFloat { state.screenLayout.closedHeight }

    var body: some View {
        IslandPageStrip(state: state, width: width, position: state.pagePosition)
            .frame(width: width, alignment: .top)
            .frame(maxHeight: height, alignment: .top)
            .clipped()
            // A file drag swaps the page for the AirDrop / shelf targets.
            .opacity(state.isFileDragActive ? 0 : 1)
            .overlay(alignment: .top) {
                if state.isFileDragActive {
                    IslandFileDropView(state: state, sideInset: IslandPageLayout.sideInset)
                        .padding(.top, headerHeight)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                }
            }
            .animation(.spring(duration: 0.35, bounce: 0.3), value: state.isFileDragActive)
            .frame(width: width, height: height, alignment: .top)
    }
}

/// A single animated coordinate keeps the two pages adjacent through
/// reversals. Only mount a neighbour once it enters the viewport.
private struct IslandPageStrip: View, Animatable {
    let state: IslandState
    let width: CGFloat
    var position: CGFloat

    nonisolated var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    private var headerHeight: CGFloat { state.screenLayout.closedHeight }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(IslandPage.allCases, id: \.self) { page in
                let offset = CGFloat(page.rawValue) - min(CGFloat(IslandPage.allCases.count - 1), max(0, position))
                if abs(offset) < 1 {
                    islandPage(page)
                        .frame(width: width, alignment: .top)
                        .offset(x: offset * width)
                        .transition(.identity)
                        .allowsHitTesting(page == state.page && state.pagePreview == nil)
                        .accessibilityHidden(page != state.page)
                }
            }
        }
    }

    @ViewBuilder
    private func islandPage(_ page: IslandPage) -> some View {
        switch page {
        case .widgets:
            IslandWidgetsPageView(state: state, headerHeight: headerHeight)
        case .activity:
            IslandActivityPageView(state: state, headerHeight: headerHeight)
        }
    }
}
