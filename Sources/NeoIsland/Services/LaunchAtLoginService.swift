// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/LaunchAtLoginService.swift — GPL-3.0, see LICENSE.
// Adds an observable cached `isEnabled` so the menu bar toggle re-renders.

import Foundation
import Observation
import ServiceManagement

/// Wraps `SMAppService.mainApp` for registering/unregistering Neo Island as a
/// login item. `SMAppService.mainApp` is authoritative — `refresh()` re-reads
/// its status so the toggle stays in sync with System Settings -> General ->
/// Login Items changes that happen outside the app.
@MainActor
@Observable
final class LaunchAtLoginService {
    static let shared = LaunchAtLoginService()

    /// `.enabled` and `.requiresApproval` both count as "on": if the user
    /// approved, we run at login; if they haven't approved yet, the OS will
    /// prompt them and our registration persists in the meantime.
    private(set) var isEnabled: Bool = false

    private init() {
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = status == .enabled || status == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) throws {
        defer { refresh() }
        let service = SMAppService.mainApp
        if enabled {
            guard !isEnabled else { return }
            try service.register()
        } else {
            let status = service.status
            guard status != .notRegistered, status != .notFound else { return }
            try service.unregister()
        }
    }
}
