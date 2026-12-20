// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandPanelView.swift (springs, notchContent,
// transitioningSurface, press / pull helpers, closed pill) — GPL-3.0, see
// LICENSE. Agent sessions, pages, Clawd and the idle tuck are left out; the
// opened island shows placeholder content.

import SwiftUI

// MARK: - Animations

// Dynamic Island-style springs (duration + bounce): the island overshoots
// about 10% when it grows and dips slightly inside when it shrinks.
private let openAnimation = Animation.spring(duration: 0.45, bounce: 0.3)
/// Collapse is crisper than the open: the whole island pulls up into the
/// notch with only a small settle, like the iPhone's Dynamic Island.
private let closeAnimation = Animation.spring(duration: 0.38, bounce: 0.15)
private let popAnimation = Animation.spring(duration: 0.36, bounce: 0.45)
private let hoverAnimation = Animation.spring(duration: 0.35, bounce: 0.4)
private let pressAnimation = Animation.spring(duration: 0.28, bounce: 0.45)
/// Finger let go of a pull: wobbles back into place.
private let pullReleaseAnimation = Animation.spring(duration: 0.42, bounce: 0.55)
private let pullTrackingAnimation = Animation.interactiveSpring(duration: 0.12, extraBounce: 0)
private let pageHeightAnimation = Animation.spring(duration: 0.42, bounce: 0.22)
private let openedSurfaceUnmountDelay: TimeInterval = 0.45

struct IslandView: View {
    var state: IslandState

    @State private var keepsOpenedSurfaceMounted = false
    @State private var openedSurfaceMountGeneration: UInt64 = 0

    private var screen: IslandScreenLayout { state.screenLayout }
    private var usesOpenedVisualState: Bool { state.notchStatus == .opened }
    private var shouldRenderOpenedSurface: Bool { usesOpenedVisualState || keepsOpenedSurfaceMounted }
    private var isPopping: Bool { state.notchStatus == .popping }
    private var closedNotchHeight: CGFloat { screen.closedHeight }

    /// Single animation selection based on the current notch status.
    private var notchTransitionAnimation: Animation {
        switch state.notchStatus {
        case .opened:  return openAnimation
        case .closed:  return closeAnimation
        case .popping: return popAnimation
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Color.clear
                notchContent(availableSize: geometry.size)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear { syncOpenedSurfaceMount(with: state.notchStatus, immediate: true) }
        .onChange(of: state.notchStatus) { _, status in syncOpenedSurfaceMount(with: status) }
    }

    @ViewBuilder
    private func notchContent(availableSize: CGSize) -> some View {
        // Window is always at opened size — use opened insets unconditionally.
        let panelShadowHorizontalInset = IslandChromeMetrics.openedShadowHorizontalInset
        let panelShadowBottomInset = IslandChromeMetrics.openedShadowBottomInset
        let layoutWidth = max(0, availableSize.width - (panelShadowHorizontalInset * 2))
        let layoutHeight = max(0, availableSize.height - panelShadowBottomInset)

        let openedWidth = min(layoutWidth, IslandPageLayout.openedWidth(notchWidth: screen.notchWidth))
        let fullOpenedHeight = max(closedNotchHeight, layoutHeight)
        let openedHeight = min(fullOpenedHeight, closedNotchHeight + IslandPageLayout.contentHeight)
        let resolvedClosedPill = closedPill

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                transitioningSurface(
                    openedWidth: openedWidth,
                    openedHeight: openedHeight,
                    closedPill: resolvedClosedPill,
                    pull: pullHeight
                )

                if shouldRenderOpenedSurface {
                    openedSurfaceContent(width: openedWidth, height: openedHeight)
                        // Content fades in a beat after the shape starts
                        // growing and fades out while it closes.
                        .opacity(usesOpenedVisualState ? 1 : 0)
                        .animation(
                            usesOpenedVisualState
                                ? .spring(duration: 0.38, bounce: 0.1).delay(0.06)
                                : .easeOut(duration: 0.2),
                            value: usesOpenedVisualState
                        )
                        // The content shrinks with the shape toward the notch
                        // (same spring as the shape), so it is never cut in
                        // half by the shrinking clip.
                        .scaleEffect(
                            openedContentShapeScale(
                                openedWidth: openedWidth,
                                openedHeight: openedHeight,
                                closedWidth: resolvedClosedPill.resolvedWidth
                            ),
                            anchor: .top
                        )
                        .opacity(openedContentPullOpacity)
                        .frame(
                            width: usesOpenedVisualState ? openedWidth : resolvedClosedPill.resolvedWidth,
                            height: usesOpenedVisualState
                                ? max(closedNotchHeight, openedHeight + pullHeight)
                                : closedNotchHeight,
                            alignment: .top
                        )
                        .clipShape(transitionSurfaceShape)
                        .transition(.opacity.animation(.easeOut(duration: 0.18).delay(0.12)))
                        .allowsHitTesting(usesOpenedVisualState)
                }

                resolvedClosedPill
                    .scaleEffect(isPopping ? 1.06 : 1, anchor: .top)
                    .animation(popAnimation, value: isPopping)
                    // The pill reappears crisp once the shape has nearly
                    // landed on it, instead of fading in over the notch.
                    .opacity(usesOpenedVisualState ? 0 : 1)
                    .animation(
                        usesOpenedVisualState ? .easeOut(duration: 0.12) : .easeOut(duration: 0.16).delay(0.22),
                        value: usesOpenedVisualState
                    )
                    .allowsHitTesting(!usesOpenedVisualState)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .shadow(
                color: .white.opacity(isClosedHovered ? 0.32 : 0),
                radius: isClosedHovered ? 9 : 0
            )
        }
        .animation(pageHeightAnimation, value: openedHeight)
        .animation(pageHeightAnimation, value: openedWidth)
        .scaleEffect(usesOpenedVisualState ? 1 : (isClosedHovered ? IslandChromeMetrics.closedHoverScale : 1), anchor: .top)
        // Press: the island swells a little under the finger.
        .scaleEffect(pressScale, anchor: .top)
        .animation(pressAnimation, value: pressScale)
        // Rubber band: a downward pull narrows it slightly as it stretches,
        // and a sideways drag drags it along a little.
        .scaleEffect(x: pullNarrowing, y: 1, anchor: .top)
        .offset(x: pullOffsetX)
        .animation(pullAnimation, value: state.pullOffset)
        .animation(state.isPulling ? pullTrackingAnimation : pullReleaseAnimation, value: state.pullOffsetX)
        .animation(hoverAnimation, value: isClosedHovered)
        .padding(.horizontal, panelShadowHorizontalInset)
        .padding(.bottom, panelShadowBottomInset)
        .animation(notchTransitionAnimation, value: state.notchStatus)
    }

    // MARK: - Press and rubber-band pull

    /// Live pull applied to the island's height, kept inside the window.
    private var pullHeight: CGFloat {
        let pull = state.pullOffset
        if usesOpenedVisualState {
            return min(pull, IslandChromeMetrics.openedShadowBottomInset - 2)
        }
        return max(0, pull)
    }

    private var pullOffsetX: CGFloat {
        let limit: CGFloat = usesOpenedVisualState ? IslandChromeMetrics.openedShadowHorizontalInset - 4 : 26
        return max(-limit, min(limit, state.pullOffsetX))
    }

    private var pullNarrowing: CGFloat {
        1 - max(0, pullHeight) / 650
    }

    /// Opened content dims as the island is pushed back toward the notch.
    private var openedContentPullOpacity: Double {
        let pull = min(0, state.pullOffset)
        return Double(max(0.25, 1 + pull / 90))
    }

    /// 1 while opened; the closed pill's size relative to the opened
    /// island while closed.
    private func openedContentShapeScale(openedWidth: CGFloat, openedHeight: CGFloat, closedWidth: CGFloat) -> CGSize {
        guard !usesOpenedVisualState, openedWidth > 0, openedHeight > 0 else {
            return CGSize(width: 1, height: 1)
        }
        return CGSize(
            width: max(0.05, min(1, closedWidth / openedWidth)),
            height: max(0.05, min(1, closedNotchHeight / openedHeight))
        )
    }

    /// Finger on: track it. Let go and still open: wobble back. Let go
    /// because the pull closed the island: ride the close spring.
    private var pullAnimation: Animation {
        if state.isPulling { return pullTrackingAnimation }
        return usesOpenedVisualState ? pullReleaseAnimation : closeAnimation
    }

    private var pressScale: CGFloat {
        guard state.isPressed, !usesOpenedVisualState else { return 1 }
        return 1.06
    }

    /// Pointer is over the closed island's hit area, from the global mouse
    /// monitor (works while another app is active).
    private var isClosedHovered: Bool {
        !usesOpenedVisualState && state.isPointerOverNotch
    }

    private func syncOpenedSurfaceMount(with status: NotchStatus, immediate: Bool = false) {
        openedSurfaceMountGeneration &+= 1
        let generation = openedSurfaceMountGeneration

        switch status {
        case .opened:
            keepsOpenedSurfaceMounted = true
        case .closed, .popping:
            guard !immediate else {
                keepsOpenedSurfaceMounted = false
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + openedSurfaceUnmountDelay) {
                guard openedSurfaceMountGeneration == generation,
                      state.notchStatus != .opened else { return }
                keepsOpenedSurfaceMounted = false
            }
        }
    }

    // MARK: - Surfaces

    private var closedPill: V6ClosedPill {
        V6ClosedPill(
            mode: .idle,
            layout: screen.hasNotch ? .macbook : .external,
            height: closedNotchHeight,
            physicalNotchWidth: screen.hasNotch ? screen.notchWidth : 0,
            minWidth: 70,
            background: .black
        )
    }

    @ViewBuilder
    private func transitioningSurface(
        openedWidth: CGFloat,
        openedHeight: CGFloat,
        closedPill: V6ClosedPill,
        pull: CGFloat
    ) -> some View {
        transitionSurfaceShape
            .fill(Color.black)
            .frame(
                width: usesOpenedVisualState ? openedWidth : closedPill.resolvedWidth,
                height: max(closedNotchHeight, (usesOpenedVisualState ? openedHeight : closedNotchHeight) + pull)
            )
            .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45), value: closedPill.resolvedWidth)
    }

    private var transitionSurfaceShape: OpenedIslandSurfaceShape {
        OpenedIslandSurfaceShape(
            topProfile: screen.hasNotch ? .notch : .topBar,
            // Closed keeps small concave shoulders into the screen edge,
            // matching the closed pill, so the shape never turns square.
            topCornerRadius: usesOpenedVisualState ? NotchShape.openedTopRadius : V6ClosedPillShape.notchShoulderRadius,
            bottomCornerRadius: usesOpenedVisualState ? NotchShape.openedBottomRadius : closedNotchHeight / 2
        )
    }

    private func openedSurfaceContent(width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(V6Palette.paper)
            Text(state.subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(V6Palette.paper.opacity(0.6))
            Spacer(minLength: 0)
        }
        .padding(.top, closedNotchHeight + 10)
        .padding(.horizontal, IslandPageLayout.sideInset)
        .frame(width: width, height: height, alignment: .topLeading)
    }
}
