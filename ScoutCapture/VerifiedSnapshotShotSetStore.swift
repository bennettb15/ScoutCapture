import Foundation

/// A verified final snapshot is authoritative for shots captured before it.
struct VerifiedSnapshotShotSet: Codable, Equatable {
    let generatedAt: Date
    let shotIDs: Set<UUID>

    func allows(shotID: UUID, createdAt: Date?) -> Bool {
        shotIDs.contains(shotID) || (createdAt ?? .distantPast) > generatedAt
    }
}

protocol VerifiedSnapshotShotSetStoring {
    func load(sessionID: UUID) -> VerifiedSnapshotShotSet?
    func save(_ shotSet: VerifiedSnapshotShotSet, sessionID: UUID)
}

struct UserDefaultsVerifiedSnapshotShotSetStore: VerifiedSnapshotShotSetStoring {
    let userDefaults: UserDefaults

    func load(sessionID: UUID) -> VerifiedSnapshotShotSet? {
        guard let data = userDefaults.data(forKey: key(sessionID)) else { return nil }
        return try? JSONDecoder().decode(VerifiedSnapshotShotSet.self, from: data)
    }

    func save(_ shotSet: VerifiedSnapshotShotSet, sessionID: UUID) {
        guard let data = try? JSONEncoder().encode(shotSet) else { return }
        userDefaults.set(data, forKey: key(sessionID))
    }

    private func key(_ sessionID: UUID) -> String {
        "verified_snapshot_shot_set_\(sessionID.uuidString)"
    }
}
