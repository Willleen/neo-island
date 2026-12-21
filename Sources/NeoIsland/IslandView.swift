// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandPanelView.swift (springs, notchContent,
// transitioningSurface, press / pull / tuck helpers, closed pill) — GPL-3.0,
// see LICENSE. Agent sessions and Clawd are left out; the opened island
// shows the widgets / activity pages.

import SwiftUI

struct IslandView: View {
    var state: IslandState

    @State private var keepsOpenedSurfaceMounted = false
    @State private var openedSurfaceMountGeneration: UInt64 = 0

    var screen: IslandScreenLayout { state.screenLayout }
    var usesOpenedVisualState: Bool { state.notchStatus == .opened }
    private var shouldRenderOpenedSurface: Bool { usesOpenedVisualState || keepsOpenedSurfaceMounted }
    private var isPopping: Bool { state.notchStatus == .popping }
    var closedNotchHeight: CGFloat { screen.closedHeight }

    /// Single animation selection based on the current notch status.
    private var notchTransitionAnimation: Animation {
        switch state.notchStatus {
        case .opened:  return IslandMotion.open
        case .closed:  return IslandMotion.close
        case .popping: return IslandMotion.pop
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
        .onChange(of: state.isIdle) { _, idle in state.activityVisibilityChanged(idle: idle) }
        .onChange(of: state.notchStatus) { _, status in syncOpenedSurfaceMount(with: status) }
    }

    @ViewBuilder
    private func notchContent(availableSize: CGSize) -> some View {
        // Window is always at opened size — use opened insets unconditionally.
        let panelShadowHorizontalInset = IslandChromeMetrics.openedShadowHorizontalInset
        let panelShadowBottomInset = IslandChromeMetrics.openedShadowBottomInset
        let layoutWidth = max(0, availableSize.width - (panelShadowHorizontalInset * 2))
        let layoutHeight = max(0, availableSize.height - panelShadowBottomInset)

        // Each page has its own width and height; the window stays at the
        // largest and the shape springs between them.
        let openedWidth = min(layoutWidth, IslandPageLayout.openedWidth(for: state.page, notchWidth: screen.notchWidth))
        let fullOpenedHeight = max(closedNotchHeight, layoutHeight)
        let pageContent = IslandPageLayout.contentHeight(for: state, headerHeight: closedNotchHeight)
        // The file drop targets take the island's full height.
        let openedHeight = state.isFileDragActive
            ? fullOpenedHeight
            : min(fullOpenedHeight, closedNotchHeight + pageContent)
        let resolvedClosedPill = closedPill
        let playsLanding = state.playsLanding && !state.isPressed && !isTuckedIntoNotch

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                transitioningSurface(
                    openedWidth: openedWidth,
                    openedHeight: openedHeight,
                    closedPill: resolvedClosedPill,
                    pull: pullHeight
                )

                if shouldRenderOpenedSurface {
                    IslandOpenedContent(state: state, width: openedWidth, height: openedHeight)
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
                    .animation(IslandMotion.pop, value: isPopping)
                    // The pill reappears crisp once the shape has nearly
                    // landed on it, instead of fading in over the notch.
                    .opacity(usesOpenedVisualState || isTuckedIntoNotch ? 0 : 1)
                    .animation(
                        usesOpenedVisualState ? .easeOut(duration: 0.12) : .easeOut(duration: 0.16).delay(0.22),
                        value: usesOpenedVisualState
                    )
                    .allowsHitTesting(!usesOpenedVisualState)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            // Drive geometry from status even when hover, page or tuck
            // changes in the same transaction.
            .animation(notchTransitionAnimation, value: state.notchStatus)
            .shadow(
                color: .white.opacity(isClosedHovered ? 0.32 : 0),
                radius: isClosedHovered ? 9 : 0
            )
        }
        .animation(state.pagePreview == nil ? IslandMotion.pageSlide : IslandMotion.pullTracking,
                   value: state.pagePosition)
        .animation(IslandMotion.pageHeight, value: openedHeight)
        .animation(IslandMotion.pageHeight, value: openedWidth)
        // Only the fade waits for the island to land. A value-scoped
        // animation here would also delay the frame and content by 380 ms.
        .animation(IslandMotion.tuckedOpacityAnimation(
            opacity: tuckedOpacity, isExternal: !screen.hasNotch
        )) { surface in
            surface.opacity(tuckedOpacity)
        }
        .scaleEffect(usesOpenedVisualState || isTuckedIntoNotch ? 1 : (isClosedHovered ? IslandChromeMetrics.closedHoverScale : 1), anchor: .top)
        // Press: the island swells a little under the finger.
        .scaleEffect(pressScale, anchor: .top)
        .animation(IslandMotion.press, value: pressScale)
        // Rubber band: a downward pull narrows it slightly as it stretches,
        // and a sideways drag drags it along a little.
        .scaleEffect(x: pullNarrowing, y: 1, anchor: .top)
        .offset(x: pullOffsetX)
        .animation(pullAnimation, value: state.pullOffset)
        .animation(state.isPulling ? IslandMotion.pullTracking : IslandMotion.pullRelease, value: state.pullOffsetX)
        .scaleEffect(x: tuckedScaleX(for: resolvedClosedPill), y: tuckedScaleY, anchor: .top)
        .animation(IslandMotion.tuck(isTucked: isTuckedIntoNotch), value: isTuckedIntoNotch)
        .animation(IslandMotion.hover, value: isClosedHovered)
        // Apply the shear after tuck scaling so even the idle peek follows
        // the fingers, without moving the top edge off the camera notch.
        .modifier(IslandSwipeShear(bottomShift: swipeBottomShift))
        .animation(pullAnimation, value: swipeBottomShift)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: state.gestureCloseCount) { island, scale in
            island.scaleEffect(playsLanding ? scale : 1, anchor: .top)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(1, duration: IslandMotion.gestureLandingHold)
                CubicKeyframe(IslandMotion.gestureLandingSqueeze, duration: IslandMotion.gestureLandingSqueezeDuration)
                SpringKeyframe(1, duration: 0.31, spring: IslandMotion.gestureLandingRebound)
            }
        }
        .padding(.horizontal, panelShadowHorizontalInset)
        .padding(.bottom, panelShadowBottomInset)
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
            DispatchQueue.main.asyncAfter(deadline: .now() + IslandMotion.openedSurfaceUnmountDelay) {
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
            background: .black,
            activity: state.islandClosedActivity()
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
}
