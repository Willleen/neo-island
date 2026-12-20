// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/V6NotchContent.swift (V6ClosedPill), reduced to
// the glyph-only layout (no face, activity, label or right slot) — GPL-3.0,
// see LICENSE.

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

    static let defaultWingWidth: CGFloat = 44

    // Horizontal edge padding is identical left/right — canonical v6 pill
    // has r = h/2 semicircular bottoms, so edge inset = r keeps content
    // clear of the curve.
    private var pad: CGFloat { height / 2 }

    var resolvedWidth: CGFloat {
        switch layout {
        case .external:
            let glyphWidth: CGFloat = 24
            return max(minWidth, pad * 2 + glyphWidth)
        case .macbook:
            let wing = Self.defaultWingWidth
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

            HStack(spacing: 0) {
                UnifiedBars(mode: mode, size: 24)
                    .frame(width: 24, height: 24)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, pad)
        }
        .frame(width: resolvedWidth, height: height)
    }

    // MARK: MacBook (outer width locked)

    private var macbookBody: some View {
        ZStack {
            V6ClosedPillShape(shoulderRadius: V6ClosedPillShape.notchShoulderRadius)
                .fill(background)

            HStack(spacing: 0) {
                UnifiedBars(mode: mode, size: 24)
                    .frame(width: 24, height: 24)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, pad)
        }
        .frame(width: resolvedWidth, height: height)
    }
}
