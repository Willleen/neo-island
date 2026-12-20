// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (TimerRing,
// TimerCircleButton, BigTimerView, SlimTimerRow; localized strings inlined
// in English, the header timer chip is left out with the header) —
// GPL-3.0, see LICENSE.

import SwiftUI

/// Clock timer ring; `lineWidth` scales with the ring size.
struct TimerRing: View {
    let state: CountdownTimerState
    var size: CGFloat
    var lineWidth: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let fraction = state.phase == .finished ? 1 : max(0.001, 1 - state.progress(at: context.date))
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(IslandActivityPalette.timer, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: size, height: size)
            .animation(.linear(duration: 1), value: fraction)
        }
    }
}

struct TimerCircleButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 28
    var tint: Color = IslandActivityPalette.timer
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(tint.opacity(0.18)))
        }
        .buttonStyle(ArtPressStyle(pressedScale: 0.88))
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Timer alone: a big countdown beside a 72pt ring, like the iPhone's
/// expanded timer activity.
struct BigTimerView: View {
    var controller: CountdownTimerController

    var body: some View {
        HStack(spacing: 18) {
            if let state = controller.state {
                TimerRing(state: state, size: 72, lineWidth: 5)
                    .overlay {
                        if state.phase == .finished {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(IslandActivityPalette.timer)
                        }
                    }

                VStack(alignment: .leading, spacing: 4) {
                    if state.phase == .finished {
                        Text(TimerStrings.finished)
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    } else {
                        CountdownText(state: state, size: 40, weight: .semibold)
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.6)
                    }
                    Text(subtitle(state))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if state.phase == .finished {
                    TimerCircleButton(systemName: "checkmark", label: TimerStrings.dismiss, size: 36) {
                        controller.acknowledge()
                    }
                } else {
                    TimerCircleButton(systemName: "clock", label: TimerStrings.openClock, size: 36) {
                        controller.openClockApp()
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func subtitle(_ state: CountdownTimerState) -> String {
        let title = TimerStrings.title
        switch state.phase {
        case .running: return "\(title) · \(TimerStrings.remaining)"
        case .paused: return "\(title) · \(TimerStrings.paused)"
        case .finished: return title
        }
    }
}

/// Timer under the music: one slim row.
struct SlimTimerRow: View {
    var controller: CountdownTimerController

    var body: some View {
        HStack(spacing: 8) {
            if let state = controller.state {
                TimerRing(state: state, size: 16, lineWidth: 2.5)
                if state.phase == .finished {
                    Text(TimerStrings.finished)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    CountdownText(state: state, size: 14, weight: .semibold)
                        .foregroundStyle(.white)
                    Text(state.phase == .paused ? TimerStrings.paused : TimerStrings.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if state.phase == .finished {
                    TimerCircleButton(systemName: "checkmark", label: TimerStrings.dismiss, size: 22) {
                        controller.acknowledge()
                    }
                } else {
                    TimerCircleButton(systemName: "clock", label: TimerStrings.openClock, size: 22) {
                        controller.openClockApp()
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(IslandTileBackground())
    }
}

/// open-island's `activity.timer.*` English strings.
enum TimerStrings {
    static let title = "Timer"
    static let remaining = "Remaining"
    static let paused = "Paused"
    static let finished = "Done"
    static let dismiss = "Dismiss"
    static let openClock = "Open Clock"
}
