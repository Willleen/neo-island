// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift
// (IslandWidgetsPageView, IslandPageEmptyText; the battery tile is not
// ported) — GPL-3.0, see LICENSE.

import SwiftUI

/// Left page: small widgets (next event) as a tile, and the file shelf as
/// a strip below it.
struct IslandWidgetsPageView: View {
    var state: IslandState
    var headerHeight: CGFloat

    var body: some View {
        VStack(spacing: IslandPageLayout.widgetSpacing) {
            if state.showsCalendarCard {
                HStack(spacing: IslandPageLayout.widgetSpacing) {
                    CalendarTile(controller: state.calendar)
                }
                .frame(height: IslandPageLayout.tileHeight)
            }
            if state.shelf.isEnabled {
                ShelfStrip(store: state.shelf)
                    .frame(height: IslandPageLayout.shelfHeight)
            }
            if !state.showsCalendarCard && !state.shelf.isEnabled {
                IslandPageEmptyText(symbol: "square.grid.2x2", text: "Turn on calendar or the file shelf in Settings")
                    .frame(height: IslandPageLayout.emptyHeight)
            }
        }
        .padding(.horizontal, IslandPageLayout.sideInset)
        .padding(.top, headerHeight + IslandPageLayout.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct IslandPageEmptyText: View {
    var symbol: String
    var text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.35))
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
