// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (IslandPageLayout)
// and Sources/OpenIslandApp/Activities/IslandInteraction.swift (IslandPage)
// — GPL-3.0, see LICENSE. The sessions page and Clawd's floor are left out.

import CoreGraphics

/// The opened island's pages, left to right. Two-finger swipes move
/// between them.
enum IslandPage: Int, CaseIterable, Sendable {
    case widgets
    case activity
}

/// Active strip inside the shelf area when both file shelf and clipboard
/// history are enabled.
enum ShelfTab: Equatable, Sendable {
    case files
    case clipboard
}

/// Sizes of the opened island's pages. The island's height follows the
/// current page, so the view and the panel controller's hit area both
/// read the page height from here.
enum IslandPageLayout {
    /// The opened notch shape draws its body inside concave top shoulders
    /// this wide, so content insets start from there.
    /// Matches `NotchShape.openedTopRadius`.
    static let shoulderInset: CGFloat = 22
    /// Visible width of the island's body (the frame adds the shoulders).
    static let bodyWidth: CGFloat = 360
    /// Room kept on each side of the notch for the album art lane.
    static let laneWidth: CGFloat = 88
    static let sideInset: CGFloat = shoulderInset + 14
    static let topPadding: CGFloat = 6
    static let bottomPadding: CGFloat = 9

    // Music: 64pt art reaching up beside the notch, title row, time bar,
    // then the transport controls centered below.
    static let heroArtSize: CGFloat = 64
    /// Distance from the island's top edge to the top of the art.
    static let heroArtTop: CGFloat = 8
    static let heroInnerInset: CGFloat = 4
    static let timeBarGap: CGFloat = 12
    static let timeBarHeight: CGFloat = 14
    /// Transport controls get their own centered row under the time bar.
    static let controlsGap: CGFloat = 6
    static let controlsHeight: CGFloat = 30
    static let slimTimerGap: CGFloat = 8
    static let slimTimerHeight: CGFloat = 32

    static let bigTimerHeight: CGFloat = 84
    static let emptyHeight: CGFloat = 64

    static let tileHeight: CGFloat = 66
    static let shelfHeight: CGFloat = 54
    static let widgetSpacing: CGFloat = 8

    /// Frame width of the opened island for a page: the body plus the
    /// shoulders, widened when the notch needs it so the lanes beside it
    /// keep `laneWidth`.
    static func openedWidth(for page: IslandPage, notchWidth: CGFloat) -> CGFloat {
        max(bodyWidth, notchWidth + 2 * laneWidth) + 2 * shoulderInset
    }

    /// Window width for the paged island: wide enough for its widest page.
    /// Narrower pages draw a narrower island inside it.
    static func pagesWidth(notchWidth: CGFloat) -> CGFloat {
        IslandPage.allCases
            .map { openedWidth(for: $0, notchWidth: notchWidth) }
            .max() ?? openedWidth(for: .activity, notchWidth: notchWidth)
    }

    /// Largest content height any page can take below the header. The
    /// window keeps this size; each page draws the island only as tall as
    /// it needs.
    static func maxContentHeight(headerHeight: CGFloat) -> CGFloat {
        max(
            activityHeight(hasMusic: true, showsTimeBar: true, hasTimer: true, headerHeight: headerHeight),
            // Timer first, with the link back to the music below it.
            slimTimerHeight + activityHeight(hasMusic: false, showsTimeBar: false, hasTimer: true, headerHeight: headerHeight),
            widgetsHeight(hasTiles: true, hasShelf: true)
        )
    }

    static func showsTimeBar(_ info: NowPlayingInfo) -> Bool {
        info.duration != nil && info.elapsed != nil
    }

    /// Height of the current page's area below the header.
    @MainActor
    static func contentHeight(for state: IslandState, headerHeight: CGFloat) -> CGFloat {
        let position = state.pagePosition
        if position == CGFloat(state.page.rawValue) {
            return contentHeight(for: state, page: state.page, headerHeight: headerHeight)
        }
        let widgets = contentHeight(for: state, page: .widgets, headerHeight: headerHeight)
        let activity = contentHeight(for: state, page: .activity, headerHeight: headerHeight)
        return widgets + (activity - widgets) * position
    }

    @MainActor
    private static func contentHeight(for state: IslandState, page: IslandPage, headerHeight: CGFloat) -> CGFloat {
        switch page {
        case .activity:
            let info = state.showsMusicHero ? state.nowPlaying.info : nil
            let musicLinkHeight = !state.showsMusicHero && state.showsNowPlayingCard ? slimTimerHeight : 0
            return musicLinkHeight + activityHeight(
                hasMusic: info != nil,
                showsTimeBar: info.map { Self.showsTimeBar($0) } ?? false,
                hasTimer: state.showsTimerCard,
                headerHeight: headerHeight
            )
        case .widgets:
            return widgetsHeight(
                hasTiles: state.showsCalendarCard,
                hasShelf: state.showsShelfArea
            )
        }
    }

    static let timeBarTrackHeight: CGFloat = 4
    static let elapsedLabelWidth: CGFloat = 30
    static let remainingLabelWidth: CGFloat = 34
    static let timeBarLabelGap: CGFloat = 8

    static func activityHeight(hasMusic: Bool, showsTimeBar: Bool, hasTimer: Bool, headerHeight: CGFloat) -> CGFloat {
        if hasMusic {
            // The art starts inside the header, so only the part below the
            // header counts.
            var height = max(0, heroArtTop + heroArtSize - headerHeight)
            if showsTimeBar { height += timeBarGap + timeBarHeight }
            height += controlsGap + controlsHeight
            if hasTimer { height += slimTimerGap + slimTimerHeight }
            return height + bottomPadding
        }
        return topPadding + (hasTimer ? bigTimerHeight : emptyHeight) + bottomPadding
    }

    static func widgetsHeight(hasTiles: Bool, hasShelf: Bool) -> CGFloat {
        var parts: [CGFloat] = []
        if hasTiles { parts.append(tileHeight) }
        if hasShelf { parts.append(shelfHeight) }
        if parts.isEmpty { parts.append(emptyHeight) }
        let spacing = widgetSpacing * CGFloat(parts.count - 1)
        return topPadding + parts.reduce(0, +) + spacing + bottomPadding
    }
}
