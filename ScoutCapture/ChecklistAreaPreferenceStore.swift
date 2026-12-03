import SwiftUI

/// Persists the selected area filter separately for each checklist and session.
protocol ChecklistAreaPreferenceStoring {
    func load(list: String, sessionID: UUID) -> String?
    func save(_ rawValue: String?, list: String, sessionID: UUID)
}

struct UserDefaultsChecklistAreaPreferenceStore: ChecklistAreaPreferenceStoring {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(list: String, sessionID: UUID) -> String? {
        defaults.string(forKey: key(list: list, sessionID: sessionID))
    }

    func save(_ rawValue: String?, list: String, sessionID: UUID) {
        let key = key(list: list, sessionID: sessionID)
        if let rawValue {
            defaults.set(rawValue, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private func key(list: String, sessionID: UUID) -> String {
        "ScoutCapture.checklistArea.\(list).\(sessionID.uuidString)"
    }
}

private struct ChecklistAreaPreferenceStoreKey: EnvironmentKey {
    static let defaultValue: any ChecklistAreaPreferenceStoring = UserDefaultsChecklistAreaPreferenceStore()
}

extension EnvironmentValues {
    var checklistAreaPreferenceStore: any ChecklistAreaPreferenceStoring {
        get { self[ChecklistAreaPreferenceStoreKey.self] }
        set { self[ChecklistAreaPreferenceStoreKey.self] = newValue }
    }
}
