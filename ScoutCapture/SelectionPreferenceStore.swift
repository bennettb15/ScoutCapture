import Foundation

/// Persists the user's current property and organization selection across launches.
protocol SelectionPreferenceStoring {
    func selectedPropertyID() -> UUID?
    func saveSelectedPropertyID(_ id: UUID?)
    func activeOrganizationID(for userID: UUID?) -> UUID?
    func saveActiveOrganizationID(_ id: UUID?, for userID: UUID?)
}

struct UserDefaultsSelectionPreferenceStore: SelectionPreferenceStoring {
    let userDefaults: UserDefaults
    private let selectedPropertyKey = "scoutcapture.selectedPropertyID"
    private let activeOrganizationKeyPrefix = "scoutcapture.activeOrganizationID"

    func selectedPropertyID() -> UUID? {
        userDefaults.string(forKey: selectedPropertyKey).flatMap(UUID.init(uuidString:))
    }

    func saveSelectedPropertyID(_ id: UUID?) {
        if let id {
            userDefaults.set(id.uuidString, forKey: selectedPropertyKey)
        } else {
            userDefaults.removeObject(forKey: selectedPropertyKey)
        }
    }

    func activeOrganizationID(for userID: UUID?) -> UUID? {
        userDefaults.string(forKey: key(for: userID)).flatMap(UUID.init(uuidString:))
    }

    func saveActiveOrganizationID(_ id: UUID?, for userID: UUID?) {
        let key = key(for: userID)
        if let id {
            userDefaults.set(id.uuidString, forKey: key)
        } else {
            userDefaults.removeObject(forKey: key)
        }
    }

    private func key(for userID: UUID?) -> String {
        guard let userID else { return activeOrganizationKeyPrefix }
        return "\(activeOrganizationKeyPrefix).\(userID.uuidString.lowercased())"
    }
}
