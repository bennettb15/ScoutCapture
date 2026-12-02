import Foundation

/// Persists photo-viewer retire and restore actions for shots and Guided rows.
protocol ShotLifecycleStoring {
    func retireShot(propertyID: UUID, sessionID: UUID, shotID: UUID, reason: String, retiredByUserID: UUID?) throws -> ShotMetadata
    func restoreRetiredShot(propertyID: UUID, sessionID: UUID, shotID: UUID) throws -> ShotMetadata
    func fetchGuidedShots(propertyID: UUID) throws -> [GuidedShot]
    func retireGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID, reason: String, retiredByUserID: UUID?) throws -> GuidedShot
    func restoreRetiredGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID) throws -> GuidedShot
}

struct LocalShotLifecycleStore: ShotLifecycleStoring {
    let store: LocalStore

    func retireShot(propertyID: UUID, sessionID: UUID, shotID: UUID, reason: String, retiredByUserID: UUID?) throws -> ShotMetadata {
        try store.retireShot(propertyID: propertyID, sessionID: sessionID, shotID: shotID,
                             reason: reason, retiredByUserID: retiredByUserID)
    }

    func restoreRetiredShot(propertyID: UUID, sessionID: UUID, shotID: UUID) throws -> ShotMetadata {
        try store.restoreRetiredShot(propertyID: propertyID, sessionID: sessionID, shotID: shotID)
    }

    func fetchGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        try store.fetchGuidedShots(propertyID: propertyID)
    }

    func retireGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID, reason: String, retiredByUserID: UUID?) throws -> GuidedShot {
        try store.retireGuidedShot(propertyID: propertyID, sessionID: sessionID,
                                   guidedShotID: guidedShotID, reason: reason,
                                   retiredByUserID: retiredByUserID)
    }

    func restoreRetiredGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID) throws -> GuidedShot {
        try store.restoreRetiredGuidedShot(propertyID: propertyID, sessionID: sessionID,
                                           guidedShotID: guidedShotID)
    }
}
