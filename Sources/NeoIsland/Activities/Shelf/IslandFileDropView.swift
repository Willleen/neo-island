// Adapted from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (IslandFileDropView,
// IslandDropTarget) — GPL-3.0, see LICENSE.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Shown while files or screenshots are dragged onto the island: drop on
/// AirDrop to pick a nearby device, or on the shelf to park and preview them.
struct IslandFileDropView: View {
    var state: IslandState
    var sideInset: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            IslandDropTarget(
                symbol: "dot.radiowaves.up.forward",
                title: "AirDrop",
                subtitle: "Drop, then pick a device",
                tint: Color(red: 0.2, green: 0.6, blue: 1)
            ) { payload in
                state.airDropPayload(payload)
            }
            if state.shelf.isEnabled {
                IslandDropTarget(
                    symbol: "tray.and.arrow.down.fill",
                    title: "Shelf",
                    subtitle: "Keep files & screenshots",
                    tint: .white
                ) { payload in
                    state.shelveDroppedPayload(payload)
                }
            }
        }
        .padding(.horizontal, sideInset)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct IslandDropTarget: View {
    let symbol: String
    let title: String
    let subtitle: String
    let tint: Color
    let onDropPayload: @MainActor @Sendable (ShelfDropPayload) -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(tint.opacity(isTargeted ? 1 : 0.85))
                .symbolEffect(.pulse, isActive: isTargeted)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
            Text(subtitle)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(tint.opacity(isTargeted ? 0.22 : 0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            tint.opacity(isTargeted ? 0.8 : 0.3),
                            style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                        )
                )
        )
        .scaleEffect(isTargeted ? 1.04 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.45), value: isTargeted)
        .onDrop(of: ShelfDropLoader.acceptedTypes, isTargeted: $isTargeted) { providers in
            let handler = onDropPayload
            ShelfDropLoader.load(from: providers) { payload in
                handler(payload)
            }
            return true
        }
    }
}
