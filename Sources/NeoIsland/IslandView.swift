import SwiftUI

struct IslandView: View {
    @Bindable var state: IslandState

    private var islandWidth: CGFloat {
        if state.isExpanded { return 360 }
        return state.isHovered ? 214 : 200
    }

    private var islandHeight: CGFloat {
        if state.isExpanded { return 120 }
        return state.isHovered ? 36 : 34
    }

    private var bottomCornerRadius: CGFloat {
        state.isExpanded ? 26 : 18
    }

    private var islandShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: bottomCornerRadius,
            bottomTrailingRadius: bottomCornerRadius,
            topTrailingRadius: 0,
            style: .continuous
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            islandContent
                .frame(width: islandWidth, height: islandHeight)
                .background(Color.black, in: islandShape)
                .overlay(
                    islandShape
                        .strokeBorder(.white.opacity(state.isExpanded ? 0.14 : 0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: state.isExpanded ? 18 : 8, y: 6)
                .contentShape(islandShape)
                .onHover { hovering in
                    state.isHovered = hovering
                }
                .onTapGesture {
                    state.toggleExpanded()
                }
                .animation(.spring(response: 0.34, dampingFraction: 0.78), value: state.isExpanded)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: state.isHovered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var islandContent: some View {
        if state.isExpanded {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(.green)
                        .frame(width: 8, height: 8)
                    Text(state.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Text(state.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))

                Spacer()

                HStack {
                    Text("Click island or menu bar to collapse")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else {
            HStack(spacing: 8) {
                Circle()
                    .fill(.green)
                    .frame(width: 7, height: 7)
                Text(state.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Image(systemName: "waveform")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .transition(.opacity)
        }
    }
}
