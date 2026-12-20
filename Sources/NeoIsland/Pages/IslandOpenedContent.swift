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
        // Only the current page is laid out, always at the island's
        // width. A page turn slides the new page in part of the way
        // while cross-fading, so fast or repeated swipes can never
        // leave a page stuck half outside the island.
        let page = state.page
        let shift = CGFloat(state.pageMoveDirection) * width * 0.3
        ZStack(alignment: .top) {
            islandPage(page)
                .frame(width: width, alignment: .top)
                .id(page)
                .transition(.asymmetric(
                    insertion: .offset(x: shift).combined(with: .opacity),
                    removal: .offset(x: -shift).combined(with: .opacity)
                ))
        }
        .frame(width: width, alignment: .top)
        .frame(maxHeight: height, alignment: .top)
        .clipped()
        .animation(IslandMotion.pageSlide, value: page)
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
