// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift
// (IslandActivityPageView; the Clock timer cards are left out) — GPL-3.0,
// see LICENSE.

import SwiftUI

/// Right page: the current main activity (music).
struct IslandActivityPageView: View {
    var state: IslandState
    var headerHeight: CGFloat

    var body: some View {
        Group {
            if state.showsMusicHero, let info = state.nowPlaying.info {
                NowPlayingHero(
                    info: info,
                    artwork: state.nowPlaying.artwork,
                    controller: state.nowPlaying,
                    isExpanded: state.notchStatus == .opened
                )
                .padding(.top, IslandPageLayout.heroArtTop)
            } else {
                IslandPageEmptyText(
                    symbol: "music.note",
                    text: "Nothing going on right now"
                )
                .frame(height: IslandPageLayout.emptyHeight)
                .padding(.top, headerHeight + IslandPageLayout.topPadding)
            }
        }
        .padding(.horizontal, IslandPageLayout.sideInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
