// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (NowPlayingHero),
// with English strings in place of LanguageManager — GPL-3.0, see LICENSE.

import AppKit
import SwiftUI

/// iPhone-style expanded music activity: big art reaching up beside the
/// notch, title and artist next to it (full width), a time bar, and the
/// controls centered underneath. Tapping the art plays / pauses.
struct NowPlayingHero: View {
    let info: NowPlayingInfo
    let artwork: NSImage?
    var controller: NowPlayingController
    var isExpanded: Bool

    /// Set once the hero is on screen, so the art zooms up both when the
    /// island opens and when the page slides in.
    @State private var hasAppeared = false

    private static let artZoomAnimation = Animation.spring(duration: 0.55, bounce: 0.38)

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 10) {
                artButton

                VStack(alignment: .leading, spacing: 2) {
                    // Long titles scroll instead of being cut to "Dazed and Co…".
                    MarqueeText(
                        text: info.title,
                        font: .system(size: 15, weight: .semibold),
                        color: .white
                    )
                    .id(info.title)
                    if !info.artist.isEmpty {
                        Text(info.artist)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: IslandPageLayout.heroArtSize, alignment: .bottom)

            if IslandPageLayout.showsTimeBar(info) {
                timeBar
                    .frame(height: IslandPageLayout.timeBarHeight)
                    .padding(.top, IslandPageLayout.timeBarGap)
            }

            controls
                .frame(maxWidth: .infinity)
                .frame(height: IslandPageLayout.controlsHeight)
                .padding(.top, IslandPageLayout.controlsGap)
        }
        .padding(.horizontal, IslandPageLayout.heroInnerInset)
        .onAppear {
            withAnimation(Self.artZoomAnimation.delay(0.04)) { hasAppeared = true }
        }
    }

    // MARK: Art

    private var artScale: CGFloat {
        hasAppeared && isExpanded ? 1 : 0.42
    }

    private var artButton: some View {
        Button {
            controller.togglePlayPause()
        } label: {
            artImage
                .frame(width: IslandPageLayout.heroArtSize, height: IslandPageLayout.heroArtSize)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    // Paused: the art dims (the play button already shows
                    // the state, so no second play glyph here).
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.black.opacity(0.5))
                        .opacity(info.isPlaying ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: info.isPlaying)
                }
                .scaleEffect(info.isPlaying ? 1 : 0.9)
                .animation(.spring(duration: 0.35, bounce: 0.4), value: info.isPlaying)
        }
        .buttonStyle(ArtPressStyle())
        .scaleEffect(artScale, anchor: .top)
        .opacity(hasAppeared && isExpanded ? 1 : 0.4)
        .animation(Self.artZoomAnimation, value: isExpanded)
        .accessibilityLabel(info.isPlaying ? "Pause" : "Play")
        .help(info.isPlaying ? "Pause" : "Play")
    }

    @ViewBuilder
    private var artImage: some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                IslandActivityPalette.music.opacity(0.22)
                Image(systemName: "music.note")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(IslandActivityPalette.music)
            }
        }
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 28) {
            controlButton("backward.fill", size: 17, label: "Previous") {
                controller.previousTrack()
            }
            controlButton(
                info.isPlaying ? "pause.fill" : "play.fill",
                size: 24,
                label: info.isPlaying ? "Pause" : "Play"
            ) {
                controller.togglePlayPause()
            }
            controlButton("forward.fill", size: 17, label: "Next") {
                controller.nextTrack()
            }
        }
        .fixedSize()
    }

    private func controlButton(
        _ systemName: String,
        size: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(ArtPressStyle(pressedScale: 0.85))
        .accessibilityLabel(label)
        .help(label)
    }

    // MARK: Time bar

    private var timeBar: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = info.elapsed(at: context.date) ?? 0
            let progress = info.progress(at: context.date) ?? 0
            let remaining = max(0, (info.duration ?? 0) - elapsed)
            HStack(spacing: IslandPageLayout.timeBarLabelGap) {
                Text(NowPlayingInfo.formatTime(elapsed))
                    .frame(minWidth: IslandPageLayout.elapsedLabelWidth, alignment: .leading)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16))
                        Capsule()
                            .fill(Color.white.opacity(0.85))
                            .frame(width: geometry.size.width * min(1, max(0, progress)))
                    }
                }
                .frame(height: IslandPageLayout.timeBarTrackHeight)
                Text("-" + NowPlayingInfo.formatTime(remaining))
                    .frame(minWidth: IslandPageLayout.remainingLabelWidth, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.45))
        }
    }
}
