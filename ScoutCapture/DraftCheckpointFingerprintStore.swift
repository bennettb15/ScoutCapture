import Foundation

/// Records the last successfully uploaded content fingerprint for each draft.
protocol DraftCheckpointFingerprintStoring {
    func load(sessionID: UUID) -> String?
    func save(_ fingerprint: String, sessionID: UUID)
}

struct UserDefaultsDraftCheckpointFingerprintStore: DraftCheckpointFingerprintStoring {
    let userDefaults: UserDefaults

    func load(sessionID: UUID) -> String? {
        userDefaults.string(forKey: key(sessionID))
    }

    func save(_ fingerprint: String, sessionID: UUID) {
        userDefaults.set(fingerprint, forKey: key(sessionID))
    }

    private func key(_ sessionID: UUID) -> String {
        "scout.draftCheckpoint.v1.\(sessionID.uuidString)"
    }
}
