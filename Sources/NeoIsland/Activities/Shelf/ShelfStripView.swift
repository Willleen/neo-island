// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (ShelfStrip,
// ShelfItemView; localized strings inlined in English) — GPL-3.0, see
// LICENSE.

import AppKit
import SwiftUI

/// Files parked on the island: a dashed full-width strip. Drop files onto
/// it, drag them back out, or send them all with AirDrop.
struct ShelfStrip: View {
    var store: ShelfStore
    var quickLook: ShelfQuickLookController
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 8) {
            if store.items.isEmpty {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text("Drop files or screenshots here")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(store.items) { item in
                            ShelfItemView(item: item, store: store, quickLook: quickLook)
                        }
                    }
                }
                .scrollIndicators(.hidden)

                shelfButton("airplayaudio", label: "AirDrop") {
                    store.airDrop(store.items)
                }
                .disabled(!store.unavailable.isEmpty)
                shelfButton("trash", label: "Clear shelf") {
                    store.removeAll()
                    quickLook.closeIfVisible()
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(isTargeted ? 0.12 : 0))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(isTargeted ? 0.5 : 0.18),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                        )
                )
        )
        .task {
            while !Task.isCancelled {
                store.refreshAvailability()
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
        .onDrop(of: ShelfDropLoader.acceptedTypes, isTargeted: $isTargeted) { providers in
            ShelfDropLoader.load(from: providers) { payload in
                store.add(payload: payload)
            }
            return true
        }
    }

    private func shelfButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ShelfItemView: View {
    let item: ShelfItem
    var store: ShelfStore
    var quickLook: ShelfQuickLookController

    var body: some View {
        let missing = store.unavailable.contains(item.id)
        VStack(spacing: 1) {
            itemPreview
            Text(item.displayName)
                .font(.system(size: 8.5))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 46)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !missing else { return }
            let urls = store.availableURLs(for: store.items)
            guard let target = store.availableURLs(for: [item]).first else { return }
            quickLook.preview(target: target, in: urls, toggleIfSame: true)
        }
        .onDrag {
            guard let url = store.availableURLs(for: [item]).first else { return NSItemProvider() }
            return NSItemProvider(object: url as NSURL)
        }
        .contextMenu {
            Button("Quick Look") {
                let urls = store.availableURLs(for: store.items)
                guard let target = store.availableURLs(for: [item]).first else { return }
                quickLook.preview(target: target, in: urls, toggleIfSame: false)
            }
            .disabled(missing)
            Button("Show in Finder") { store.reveal(item) }.disabled(missing)
            Button("AirDrop") { store.airDrop([item]) }.disabled(missing)
            Button("Remove") {
                store.remove(item)
                quickLook.updateItems(store.availableURLs(for: store.items))
            }
        }
        .overlay(alignment: .topTrailing) {
            if missing { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
        }
        .help(missing ? "Unavailable" + " · " + item.path : item.path)
        .accessibilityValue(missing ? "Unavailable" : "")
    }

    @ViewBuilder
    private var itemPreview: some View {
        if let thumbnail = store.thumbnail(for: item) {
            Image(nsImage: thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 34, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                )
        } else {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .frame(width: 28, height: 28)
        }
    }
}
