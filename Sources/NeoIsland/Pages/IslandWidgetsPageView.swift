// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift
// (IslandWidgetsPageView, IslandPageEmptyText; the battery tile is not
// ported) — GPL-3.0, see LICENSE.

import SwiftUI

/// Left page: small widgets (next event) as a tile, and the shelf area
/// (files/screenshots and optional local clipboard history) below it.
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
            if state.showsShelfArea {
                HStack(spacing: 6) {
                    if state.shelf.isEnabled && state.clipboard.isEnabled {
                        shelfTabSwitcher
                    }
                    switch state.activeShelfTab {
                    case .files:
                        ShelfStrip(store: state.shelf, quickLook: state.quickLook)
                    case .clipboard:
                        ClipboardStripView(store: state.clipboard, quickLook: state.quickLook)
                    }
                }
                .frame(height: IslandPageLayout.shelfHeight)
            }
            if !state.showsCalendarCard && !state.showsShelfArea {
                IslandPageEmptyText(
                    symbol: "square.grid.2x2",
                    text: "Turn on calendar, file shelf, or clipboard in Settings"
                )
                .frame(height: IslandPageLayout.emptyHeight)
            }
        }
        .padding(.horizontal, IslandPageLayout.sideInset)
        .padding(.top, headerHeight + IslandPageLayout.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var shelfTabSwitcher: some View {
        VStack(spacing: 4) {
            tabButton(.files, symbol: "tray.fill", label: "Files")
            tabButton(.clipboard, symbol: "doc.on.clipboard.fill", label: "Clipboard")
        }
        .frame(width: 24)
    }

    private func tabButton(_ tab: ShelfTab, symbol: String, label: String) -> some View {
        let selected = state.activeShelfTab == tab
        return Button {
            state.shelfTab = tab
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(selected ? 0.95 : 0.45))
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(selected ? 0.16 : 0.05))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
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
