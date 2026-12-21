// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandPanelView.swift (springs and the hidden
// idle island's tuck / peek math, page slide) — GPL-3.0, see LICENSE.

import SwiftUI

/// Dynamic Island-style springs (duration + bounce): the island overshoots
/// about 10% when it grows and dips slightly inside when it shrinks.
enum IslandMotion {
    static let open = Animation.spring(duration: 0.45, bounce: 0.3)
    /// Collapse is crisper than the open: the whole island pulls up into the
    /// notch with only a small settle, like the iPhone's Dynamic Island.
    static let close = Animation.spring(duration: 0.38, bounce: 0.15)
    static let pop = Animation.spring(duration: 0.36, bounce: 0.45)
    /// Landing rebound after a finger closes the island (two-finger swipe
    /// up, header drag up). neo-island addition, not upstream.
    ///
    /// The shape still closes on the crisp `close` spring: a bouncy frame
    /// spring undershoots *inside* the static closed pill that fades in on
    /// top, so the black shape and the pill visibly disagree for a frame
    /// ("twitch"). Instead the whole island — shape, pill and content
    /// together — squeezes a little past its closed size as it lands and
    /// springs back, so nothing can drift apart.
    static let gestureLandingHold: TimeInterval = 0.13
    static let gestureLandingSqueezeDuration: TimeInterval = 0.10
    static let gestureLandingSqueeze: CGFloat = 0.978
    static let gestureLandingRebound = Spring(duration: 0.28, bounce: 0.27)
    /// Coming back out of the notch, from the center, with a strong rebound.
    static let revealFromNotch = Animation.spring(duration: 0.52, bounce: 0.45)
    /// Hide: slow, nearly no bounce, melting into the notch.
    static let tuckAway = Animation.spring(duration: 0.62, bounce: 0.1)
    static let hover = Animation.spring(duration: 0.35, bounce: 0.4)
    static let press = Animation.spring(duration: 0.20, bounce: 0.18)
    /// Finger let go of a pull: wobbles back into place.
    static let pullRelease = Animation.spring(duration: 0.30, bounce: 0.24)
    static let pullTracking = Animation.interactiveSpring(duration: 0.07, extraBounce: 0)
    static let pageHeight = Animation.spring(duration: 0.42, bounce: 0.22)
    /// Page turns: crisp, with only a hint of settle, so text never swings
    /// past the island's edge.
    static let pageSlide = Animation.spring(duration: 0.36, bounce: 0.1)
    static let openedSurfaceUnmountDelay: TimeInterval = 0.45

    // MARK: - Hidden island (tucked into the notch)

    /// Horizontal scale of the tucked island: shrunk to the physical notch
    /// on a MacBook (a little wider while the hover peeks it out), a small
    /// stub on an external display.
    static func tuckedScaleX(
        isTucked: Bool,
        isPeeking: Bool,
        isExternal: Bool,
        pillWidth: CGFloat,
        physicalNotchWidth: CGFloat
    ) -> CGFloat {
        guard isTucked, pillWidth > 0 else { return 1 }
        if isExternal {
            return isPeeking ? 0.42 : 0.3
        }
        let notchFit = physicalNotchWidth / pillWidth
        return min(1, isPeeking ? notchFit * 1.08 : notchFit)
    }

    static func tuckedScaleY(isTucked: Bool, isPeeking: Bool, isExternal: Bool) -> CGFloat {
        guard isTucked else { return 1 }
        if isExternal {
            return isPeeking ? 0.5 : 0.3
        }
        return isPeeking ? 1.1 : 1
    }

    static func tuck(isTucked: Bool) -> Animation {
        isTucked ? tuckAway : revealFromNotch
    }

    /// Hidden means gone from the screen, not a stub behind the notch.
    /// Only the hover peek brings a small glowing pill back.
    static func tuckedOpacity(isTucked: Bool, isPeeking: Bool) -> Double {
        guard isTucked else { return 1 }
        return isPeeking ? 1 : 0
    }

    /// Fading out waits until the island has shrunk to notch size, so on a
    /// MacBook it melts into the notch instead of blinking out.
    static func tuckedOpacityAnimation(opacity: Double, isExternal: Bool) -> Animation {
        guard opacity == 0 else { return .easeOut(duration: 0.1) }
        return .easeIn(duration: 0.2).delay(isExternal ? 0.1 : 0.38)
    }
}
