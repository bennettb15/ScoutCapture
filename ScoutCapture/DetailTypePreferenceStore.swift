import Foundation

/// Stores the camera's editable detail types and selections, including legacy list decoding.
protocol DetailTypePreferenceStoring {
    func loadItems(key: String, legacyKeys: [String]) -> [DetailTypesModel.DetailTypeItem]
    func saveItems(_ items: [DetailTypesModel.DetailTypeItem], key: String)
    func selectedValue(key: String, legacyKeys: [String]) -> String
    func saveSelectedValue(_ value: String, key: String)
    func hasCompletedMigration(key: String) -> Bool
    func markMigrationComplete(key: String)
}

struct UserDefaultsDetailTypePreferenceStore: DetailTypePreferenceStoring {
    let userDefaults: UserDefaults

    func loadItems(key: String, legacyKeys: [String]) -> [DetailTypesModel.DetailTypeItem] {
        if let data = userDefaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DetailTypesModel.DetailTypeItem].self, from: data) {
            return decoded
        }

        for legacyKey in legacyKeys {
            if let data = userDefaults.data(forKey: legacyKey),
               let decoded = try? JSONDecoder().decode([DetailTypesModel.DetailTypeItem].self, from: data) {
                return decoded
            }
            if let data = userDefaults.data(forKey: legacyKey),
               let decoded = try? JSONDecoder().decode([String].self, from: data) {
                return decoded.map { DetailTypesModel.DetailTypeItem(name: $0) }
            }
        }
        return []
    }

    func saveItems(_ items: [DetailTypesModel.DetailTypeItem], key: String) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        userDefaults.set(data, forKey: key)
    }

    func selectedValue(key: String, legacyKeys: [String]) -> String {
        for candidate in [key] + legacyKeys {
            if let value = userDefaults.string(forKey: candidate) { return value }
        }
        return ""
    }

    func saveSelectedValue(_ value: String, key: String) {
        userDefaults.set(value, forKey: key)
    }

    func hasCompletedMigration(key: String) -> Bool { userDefaults.bool(forKey: key) }
    func markMigrationComplete(key: String) { userDefaults.set(true, forKey: key) }
}
