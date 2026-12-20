// Copied verbatim from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (MarqueeText,
// ArtPressStyle) — GPL-3.0, see LICENSE.

import SwiftUI

/// One line of text that scrolls sideways when it doesn't fit, like the
/// iPhone's music activity. Short text sits still.
struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color

    private let gap: CGFloat = 32
    private let pointsPerSecond: CGFloat = 28

    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    private var overflows: Bool {
        boxWidth > 0 && textWidth > boxWidth + 0.5
    }

    var body: some View {
        // A truncating copy sets the height and takes whatever width the
        // row offers; the real text slides inside it.
        Text(text)
            .font(font)
            .lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { boxWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { _, width in boxWidth = width }
                }
            )
            .overlay(alignment: .leading) {
                HStack(spacing: gap) {
                    label
                        .background(
                            GeometryReader { geometry in
                                Color.clear
                                    .onAppear { textWidth = geometry.size.width }
                                    .onChange(of: geometry.size.width) { _, width in textWidth = width }
                            }
                        )
                    if overflows { label }
                }
                .fixedSize()
                .offset(x: offset)
            }
            .clipped()
            .mask(edgeFade)
            .onAppear { restart() }
            .onChange(of: overflows) { _, _ in restart() }
    }

    private var label: some View {
        Text(text)
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }

    private var edgeFade: LinearGradient {
        let fade: CGFloat = overflows ? 0.06 : 0
        return LinearGradient(
            stops: [
                .init(color: overflows ? .clear : .black, location: 0),
                .init(color: .black, location: fade),
                .init(color: .black, location: 1 - fade),
                .init(color: overflows ? .clear : .black, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func restart() {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { offset = 0 }
        guard overflows else { return }
        let distance = textWidth + gap
        DispatchQueue.main.async {
            withAnimation(
                .linear(duration: Double(distance / pointsPerSecond))
                    .delay(1.6)
                    .repeatForever(autoreverses: false)
            ) {
                offset = -distance
            }
        }
    }
}

/// Springy press feedback for the art and the transport buttons.
struct ArtPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.spring(duration: 0.25, bounce: 0.5), value: configuration.isPressed)
    }
}
