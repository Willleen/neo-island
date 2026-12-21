extension IslandState {
    var isIdle: Bool { islandClosedActivity() == nil }

    var canRevealIsland: Bool {
        isManuallyHidden || (isIslandTuckedAway && !fullscreenHiding.hidesIsland)
    }

    func revealClosedIsland() {
        isManuallyHidden = false
        idleRevealed = isIdle
    }

    /// A manual reveal lasts for this idle period. Do not close a shelf
    /// the user is working in just because background playback ended.
    func activityVisibilityChanged(idle: Bool) {
        idleRevealed = false
        if idle { isPointerOverNotch = false }
        guard idle, notchStatus == .opened, page == .activity,
              !isFileDragActive, !isPressed, !isPulling, pagePreview == nil else { return }
        notchClose()
    }
}
