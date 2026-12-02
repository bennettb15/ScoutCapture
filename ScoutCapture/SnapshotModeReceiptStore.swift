import Foundation

/// Remembers which verified snapshot has already repaired a property's session modes.
protocol SnapshotModeReceiptStoring {
    func load(propertyID: UUID) -> UUID?
    func save(snapshotID: UUID, propertyID: UUID)
}

struct UserDefaultsSnapshotModeReceiptStore: SnapshotModeReceiptStoring {
    let userDefaults: UserDefaults

    func load(propertyID: UUID) -> UUID? {
        guard let raw = userDefaults.string(forKey: key(propertyID)) else { return nil }
        return UUID(uuidString: raw)
    }

    func save(snapshotID: UUID, propertyID: UUID) {
        userDefaults.set(snapshotID.uuidString, forKey: key(propertyID))
    }

    private func key(_ propertyID: UUID) -> String {
        "scout.snapshotSessionModes.v5.\(propertyID.uuidString)"
    }
}
