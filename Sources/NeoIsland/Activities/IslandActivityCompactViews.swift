// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (closed pill wings,
// CountdownText, EqualizerBars, IslandActivityPulse) — GPL-3.0, see
// LICENSE.

import AppKit
import SwiftUI

// MARK: - Closed pill wings

/// Left wing of the closed island while an activity owns it.
struct IslandActivityLeadingView: View {
    let activity: IslandCompactActivity

    var body: some View {
        IslandActivityPulse(isActive: activity.isAlerting) {
            if let artwork = activity.artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else {
                Image(systemName: activity.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(activity.tint)
                    .frame(width: IslandCompactActivity.symbolWidth, height: 16)
            }
        }
    }
}

/// Right wing of the closed island while an activity owns it.
struct IslandActivityTrailingView: View {
    let activity: IslandCompactActivity

    var body: some View {
        IslandActivityPulse(isActive: activity.isAlerting) {
            switch activity.content {
            case .countdown(let state):
                CountdownText(state: state, size: 11.5)
                    .foregroundStyle(activity.tint)
            case .text(let text):
                Text(text)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(activity.tint)
            case .equalizer(let isPlaying):
                EqualizerBars(isPlaying: isPlaying, tint: activity.tint)
                    .frame(width: IslandCompactActivity.equalizerWidth, height: 14)
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(activity.tint)
                    .frame(width: IslandCompactActivity.symbolWidth, height: 16)
            case .level(let value):
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.18))
                    Capsule()
                        .fill(activity.tint)
                        .frame(width: IslandCompactActivity.levelWidth * min(1, max(0, value)))
                }
                .frame(width: IslandCompactActivity.levelWidth, height: 4)
                .animation(.easeOut(duration: 0.12), value: value)
            }
        }
    }
}

/// `mm:ss` that ticks by itself while running; static while paused.
struct CountdownText: View {
    let state: CountdownTimerState
    var size: CGFloat = 11.5
    var weight: Font.Weight = .semibold

    var body: some View {
        if state.phase == .running {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                label(at: context.date)
            }
        } else {
            label(at: .now)
        }
    }

    private func label(at date: Date) -> some View {
        Text(CountdownTimerState.format(state.remaining(at: date)))
            .font(.system(size: size, weight: weight, design: .monospaced))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Four bars bouncing at different speeds, like the iPhone music activity.
struct EqualizerBars: View {
    let isPlaying: Bool
    let tint: Color

    private static let speeds: [Double] = [5.1, 7.3, 4.2, 6.4]
    private static let phases: [Double] = [0, 1.3, 2.1, 0.7]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(tint)
                        .frame(width: 2.5, height: barHeight(index: index, time: t))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func barHeight(index: Int, time: Double) -> CGFloat {
        guard isPlaying else { return 3 }
        let wave = sin(time * Self.speeds[index] + Self.phases[index])
        return CGFloat(4 + (wave + 1) / 2 * 10)
    }
}

/// Opacity "breathing" used for alerting activities.
private struct IslandActivityPulse<Content: View>: View {
    let isActive: Bool
    @ViewBuilder var content: () -> Content
    @State private var dimmed = false

    var body: some View {
        content()
            .opacity(isActive && dimmed ? 0.35 : 1)
            .onAppear { updateAnimation() }
            .onChange(of: isActive) { _, _ in updateAnimation() }
    }

    private func updateAnimation() {
        if isActive {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                dimmed = true
            }
        } else {
            withAnimation(.default) { dimmed = false }
        }
    }
}
