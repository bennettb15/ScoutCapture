import Foundation

protocol CameraDebugPreferenceStoring {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}

struct UserDefaultsCameraDebugPreferenceStore: CameraDebugPreferenceStoring {
    var userDefaults: UserDefaults
    private let key = "scout.debug.enabled.v1"

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    var isEnabled: Bool { userDefaults.bool(forKey: key) }

    func setEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: key)
    }
}
