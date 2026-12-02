import Foundation

/// Persists the last read position for each organization and sync entity.
protocol SyncCursorStoring {
    func read(entity: String, orgID: UUID) -> Date?
    func write(entity: String, orgID: UUID, date: Date)
    func clear(orgID: UUID)
}

struct UserDefaultsSyncCursorStore: SyncCursorStoring {
    let userDefaults: UserDefaults

    func read(entity: String, orgID: UUID) -> Date? {
        let cursorKey = key(entity: entity, orgID: orgID)
        guard userDefaults.object(forKey: cursorKey) != nil else { return nil }
        return Date(timeIntervalSinceReferenceDate: userDefaults.double(forKey: cursorKey))
    }

    func write(entity: String, orgID: UUID, date: Date) {
        userDefaults.set(date.timeIntervalSinceReferenceDate, forKey: key(entity: entity, orgID: orgID))
    }

    func clear(orgID: UUID) {
        userDefaults.removeObject(forKey: key(entity: "properties", orgID: orgID))
        userDefaults.removeObject(forKey: key(entity: "sessions", orgID: orgID))
    }

    private func key(entity: String, orgID: UUID) -> String {
        "scoutcapture.syncCursor.\(entity).\(orgID.uuidString.lowercased())"
    }
}
