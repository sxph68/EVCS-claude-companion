import Foundation
import ServiceManagement

/// Starts EVCS when you log in. On by default; the menu can turn it off.
@MainActor
enum LoginItem {
    private static let offKey = "openAtLoginOff"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Called at launch: keeps the login item registered unless the user turned it off.
    /// Re-registering each launch also follows a rebuilt or moved EVCS.app.
    static func applyPreference() {
        guard !UserDefaults.standard.bool(forKey: offKey) else { return }
        try? SMAppService.mainApp.register()
    }

    static func set(_ on: Bool) throws {
        UserDefaults.standard.set(!on, forKey: offKey)
        if on {
            try SMAppService.mainApp.register()
        } else if SMAppService.mainApp.status == .enabled {
            try SMAppService.mainApp.unregister()
        }
    }
}
