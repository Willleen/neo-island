// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/V6NotchContent.swift (V6ClosedPill), reduced to
// the glyph and compact-activity layouts (no face, label, right slot or
// Clawd crossing) — GPL-3.0, see LICENSE.

import SwiftUI

enum V6ClosedLayout: Equatable {
    /// Physical notch: the pill is locked to `wing + notch + wing`.
    case macbook
    /// External display: a free-standing, content-sized pill.
    case external
}

struct V6ClosedPill: View {
    var mode: UnifiedBars.Mode
    var layout: V6ClosedLayout
    var height: CGFloat
    var physicalNotchWidth: CGFloat
    var minWidth: CGFloat
    var background: Color
    /// Live activity (now playing, …) that takes over both wings when set.
    var activity: IslandCompactActivity? = nil

    static let defaultWingWidth: CGFloat = 44

    /// Width of each wing beside the physical notch. Grows when an activity
    /// needs more room than the default, like the iPhone Dynamic Island.
    static func macbookWingWidth(activity: IslandCompactActivity?, height: CGFloat) -> CGFloat {
        guard let activity else { return defaultWingWidth }
        let content = max(IslandCompactActivity.symbolWidth, activity.trailingWidth)
        return max(defaultWingWidth, height / 2 + content + 6)
    }

    // Horizontal edge padding is identical left/right — canonical v6 pill
    // has r = h/2 semicircular bottoms, so edge inset = r keeps content
    // clear of the curve.
    private var pad: CGFloat { height / 2 }

    // Minimum breathing room between the left and right wing content so
    // they never touch at small widths.
    private static let innerGap: CGFloat = 6

    var resolvedWidth: CGFloat {
        switch layout {
        case .external:
            if let activity {
                let content = IslandCompactActivity.symbolWidth + Self.innerGap + activity.trailingWidth
                return max(minWidth, pad * 2 + content + 8)
            }
            let glyphWidth: CGFloat = 24
            return max(minWidth, pad * 2 + glyphWidth)
        case .macbook:
            let wing = Self.macbookWingWidth(activity: activity, height: height)
            return wing + physicalNotchWidth + wing
        }
    }

    var body: some View {
        switch layout {
        case .external: externalBody
        case .macbook:  macbookBody
        }
    }

    // MARK: External (fluid)

    private var externalBody: some View {
        ZStack {
            V6ClosedPillShape()
                .fill(background)

            content
        }
        .frame(width: resolvedWidth, height: height)
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45), value: activityKey)
    }

    // MARK: MacBook (outer width locked)

    private var macbookBody: some View {
        ZStack {
            V6ClosedPillShape(shoulderRadius: V6ClosedPillShape.notchShoulderRadius)
                .fill(background)

            content
        }
        .frame(width: resolvedWidth, height: height)
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45), value: activityKey)
    }

    private var activityKey: AnyHashable {
        AnyHashable([
            AnyHashable(activity?.kind.rawValue ?? ""),
            AnyHashable(activity?.isAlerting ?? false),
        ])
    }

    @ViewBuilder
    private var content: some View {
        if let activity {
            activityRow(activity)
        } else {
            HStack(spacing: 0) {
                UnifiedBars(mode: mode, size: 24)
                    .frame(width: 24, height: 24)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, pad)
            .transition(.opacity)
        }
    }

    /// Activity symbol (or album art) on the left wing, value on the right
    /// wing.
    private func activityRow(_ activity: IslandCompactActivity) -> some View {
        HStack(spacing: 0) {
            IslandActivityLeadingView(activity: activity)
            Spacer(minLength: Self.innerGap)
            IslandActivityTrailingView(activity: activity)
        }
        .padding(.horizontal, pad)
        .transition(.opacity)
    }
}
