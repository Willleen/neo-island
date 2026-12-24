import AppKit
import Foundation
import Quartz

/// Native Quick Look (`QLPreviewPanel`) coordinator for files, staged
/// screenshots, and clipboard media/file references.
@MainActor
final class ShelfQuickLookController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    private(set) var items: [URL] = []
    private(set) var currentIndex: Int = 0

    var currentURL: URL? {
        let index: Int
        if isVisible {
            let panelIndex = QLPreviewPanel.shared().currentPreviewItemIndex
            index = items.indices.contains(panelIndex) ? panelIndex : currentIndex
        } else {
            index = currentIndex
        }
        return items.indices.contains(index) ? items[index] : nil
    }

    var isVisible: Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
    }

    /// Resolves the existing previewable URLs and the index of `target`.
    /// Missing files are skipped; if `target` itself does not exist, returns nil.
    nonisolated static func previewSelection(
        for target: URL,
        in candidates: [URL],
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> (items: [URL], index: Int)? {
        let targetResolved = target.standardizedFileURL.resolvingSymlinksInPath().path
        guard fileExists(target.path) || fileExists(targetResolved) else { return nil }

        var valid: [URL] = []
        var seen = Set<String>()
        var targetIndex: Int?

        for url in candidates where url.isFileURL {
            let resolved = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard !seen.contains(resolved), fileExists(url.path) else { continue }
            seen.insert(resolved)
            if resolved == targetResolved {
                targetIndex = valid.count
            }
            valid.append(url)
        }

        if let targetIndex {
            return (valid, targetIndex)
        }
        valid.insert(target, at: 0)
        return (valid, 0)
    }

    @discardableResult
    func preview(target: URL, in candidates: [URL] = [], toggleIfSame: Bool = false) -> Bool {
        guard let selection = Self.previewSelection(for: target, in: candidates) else {
            return false
        }
        return present(urls: selection.items, startingAt: selection.index, toggleIfSame: toggleIfSame)
    }

    @discardableResult
    func present(urls: [URL], startingAt index: Int = 0, toggleIfSame: Bool = false) -> Bool {
        let valid = urls.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty else {
            closeIfVisible()
            return false
        }
        let clampedIndex = min(max(0, index), valid.count - 1)
        let target = valid[clampedIndex]

        if toggleIfSame, isVisible,
           currentURL?.standardizedFileURL.resolvingSymlinksInPath() == target.standardizedFileURL.resolvingSymlinksInPath() {
            closeIfVisible()
            return true
        }

        items = valid
        currentIndex = clampedIndex

        guard let panel = QLPreviewPanel.shared() else { return false }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.currentPreviewItemIndex = clampedIndex
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    func updateItems(_ urls: [URL]) {
        items = urls.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
        if items.isEmpty {
            currentIndex = 0
            closeIfVisible()
            return
        }
        currentIndex = min(currentIndex, items.count - 1)
        if isVisible, let panel = QLPreviewPanel.shared() {
            panel.reloadData()
            panel.currentPreviewItemIndex = currentIndex
        }
    }

    func closeIfVisible() {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            QLPreviewPanel.shared().orderOut(nil)
        }
    }

    // MARK: - Responder chain hooks (called by NotchPanel)

    func beginControl(of panel: QLPreviewPanel) {
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        if items.indices.contains(currentIndex) {
            panel.currentPreviewItemIndex = currentIndex
        }
    }

    func endControl(of panel: QLPreviewPanel) {
        if panel.dataSource === self { panel.dataSource = nil }
        if panel.delegate === self { panel.delegate = nil }
    }

    // MARK: - QLPreviewPanelDataSource

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { items.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            guard items.indices.contains(index) else { return nil }
            return items[index]
        }
        return url.map { $0 as NSURL }
    }
}
