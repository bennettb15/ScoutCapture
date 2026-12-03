import Foundation

/// Keeps the legacy per-property capture profile fallback separate from the property catalog.
protocol PropertyCaptureProfilePreferenceStoring {
    func profile(for propertyID: UUID) -> CaptureProfile?
    func saveProfile(_ profile: CaptureProfile, for propertyID: UUID)
}

struct UserDefaultsPropertyCaptureProfilePreferenceStore: PropertyCaptureProfilePreferenceStoring {
    let userDefaults: UserDefaults

    func profile(for propertyID: UUID) -> CaptureProfile? {
        CaptureProfile(storedValue: userDefaults.string(forKey: key(for: propertyID)))
    }

    func saveProfile(_ profile: CaptureProfile, for propertyID: UUID) {
        userDefaults.set(profile.rawValue, forKey: key(for: propertyID))
    }

    private func key(for propertyID: UUID) -> String {
        "scout.captureProfile.property.\(propertyID.uuidString)"
    }
}
