import AppKit
import SwiftUI

/// Local clipboard history strip on the widgets page: shows recent text,
/// image, and file reference copies. Click to re-copy silently, drag out to
/// any target app, or right-click for Quick Look / Finder / Remove.
struct ClipboardStripView: View {
    var store: ClipboardHistoryStore
    var quickLook: ShelfQuickLookController

    var body: some View {
        HStack(spacing: 8) {
            if store.items.isEmpty {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Text("Copied text, images and files appear here")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(store.items) { item in
                            ClipboardItemCard(item: item, store: store, quickLook: quickLook)
                        }
                    }
                }
                .scrollIndicators(.hidden)

                Button {
                    store.removeAll()
                    quickLook.closeIfVisible()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear clipboard history")
                .help("Clear clipboard history")
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }
}

private struct ClipboardItemCard: View {
    let item: ClipboardItem
    var store: ClipboardHistoryStore
    var quickLook: ShelfQuickLookController
    @State private var justCopied = false

    var body: some View {
        cardContent
            .frame(height: 40)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(justCopied ? 0.16 : 0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(justCopied ? 0.35 : 0.12), lineWidth: 0.75)
                    )
            )
            .overlay(alignment: .topTrailing) {
                if justCopied {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.green)
                        .padding(2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if store.recopy(item) {
                    flashCopiedState()
                }
            }
            .onDrag {
                store.dragItemProvider(for: item) ?? NSItemProvider()
            }
            .contextMenu {
                Button("Copy") {
                    if store.recopy(item) {
                        flashCopiedState()
                    }
                }
                if let url = store.previewURL(for: item) {
                    Button("Quick Look") {
                        let urls = store.items.compactMap { store.previewURL(for: $0) }
                        quickLook.preview(target: url, in: urls, toggleIfSame: false)
                    }
                }
                if case .files = item.kind {
                    let existing = item.fileURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
                    Button("Show in Finder") {
                        if !existing.isEmpty {
                            NSWorkspace.shared.activateFileViewerSelecting(existing)
                        }
                    }
                    .disabled(existing.isEmpty)
                }
                Divider()
                Button("Remove") {
                    let removedPreviewURL = store.previewURL(for: item)
                    store.remove(item)
                    if let removedPreviewURL, quickLook.currentURL == removedPreviewURL {
                        quickLook.updateItems(store.items.compactMap { store.previewURL(for: $0) })
                    }
                }
            }
            .help(tooltipText)
    }

    @ViewBuilder
    private var cardContent: some View {
        switch item.kind {
        case .text:
            Text(item.previewTitle)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: 76, alignment: .leading)
        case .image:
            if let thumbnail = store.thumbnail(for: item) {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 38, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 34)
            }
        case .files(let paths):
            HStack(spacing: 4) {
                if let thumbnail = store.thumbnail(for: item) {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else if let first = paths.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                        .resizable()
                        .frame(width: 22, height: 22)
                }
                Text(item.previewTitle)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: 54, alignment: .leading)
            }
        }
    }

    private var tooltipText: String {
        switch item.kind {
        case .text(let value):
            return String(value.prefix(240))
        case .image(_, let width, let height, _):
            return "Image · \(width)×\(height) (click to copy)"
        case .files(let paths):
            return paths.joined(separator: "\n")
        }
    }

    private func flashCopiedState() {
        withAnimation(.easeOut(duration: 0.15)) { justCopied = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(850))
            withAnimation(.easeOut(duration: 0.2)) { justCopied = false }
        }
    }
}
