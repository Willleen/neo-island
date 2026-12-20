// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (IslandFileDropView,
// IslandDropTarget, DropURLCollector; localized strings inlined in English)
// — GPL-3.0, see LICENSE.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Shown while files are dragged onto the island: drop on AirDrop to pick
/// a nearby device in the system AirDrop picker, or on the shelf to park
/// the files on the island.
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
            ) { urls in
                state.airDropFiles(urls)
            }
            if state.shelf.isEnabled {
                IslandDropTarget(
                    symbol: "tray.and.arrow.down.fill",
                    title: "Shelf",
                    subtitle: "Keep it on the island",
                    tint: .white
                ) { urls in
                    state.shelveDroppedFiles(urls)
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
    let onDropURLs: @MainActor @Sendable ([URL]) -> Void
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
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            loadURLs(from: providers)
            return true
        }
    }

    private func loadURLs(from providers: [NSItemProvider]) {
        let group = DispatchGroup()
        let collected = DropURLCollector()
        let handler = onDropURLs
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { collected.append(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let urls = collected.urls
            MainActor.assumeIsolated {
                handler(urls)
            }
        }
    }
}

/// Thread-safe bag for URLs loaded on provider callback queues.
private final class DropURLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []

    func append(_ url: URL) {
        lock.lock()
        storage.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
