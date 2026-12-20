// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift
// (IslandActivityPageView) — GPL-3.0, see LICENSE.

import SwiftUI

/// Right page: the current main activity (music, Clock timer).
struct IslandActivityPageView: View {
    var state: IslandState
    var headerHeight: CGFloat

    var body: some View {
        Group {
            if state.showsMusicHero, let info = state.nowPlaying.info {
                VStack(spacing: 0) {
                    NowPlayingHero(
                        info: info,
                        artwork: state.nowPlaying.artwork,
                        controller: state.nowPlaying,
                        isExpanded: state.notchStatus == .opened
                    )
                    if state.showsTimerCard {
                        SlimTimerRow(controller: state.countdown)
                            .frame(height: IslandPageLayout.slimTimerHeight)
                            .padding(.top, IslandPageLayout.slimTimerGap)
                    }
                }
                .padding(.top, IslandPageLayout.heroArtTop)
            } else if state.showsTimerCard {
                VStack(spacing: 0) {
                    BigTimerView(controller: state.countdown)
                        .frame(height: IslandPageLayout.bigTimerHeight)
                    if state.showsNowPlayingCard, let info = state.nowPlaying.info {
                        Button {
                            state.openedOnTimer = false
                        } label: {
                            Label(info.title, systemImage: "music.note")
                                .lineLimit(1)
                        }
                        .buttonStyle(.link)
                        .frame(height: IslandPageLayout.slimTimerHeight)
                    }
                }
                .padding(.top, headerHeight + IslandPageLayout.topPadding)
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
