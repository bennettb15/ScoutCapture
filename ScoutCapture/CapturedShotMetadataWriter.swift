import Foundation

/// Projects captured photo and Guided checklist data into local session JSON.
protocol CapturedShotMetadataWriting {
    func upsertShotMetadata(_ shot: ShotMetadata) throws
    func persistCapturedShot(
        _ shot: ShotMetadata, propertyID: UUID, sessionID: UUID,
        captureProfile: CaptureProfile, replaceGuidedKey: Bool
    ) throws -> Int
    func appendRestoredShot(_ shot: ShotMetadata, propertyID: UUID, sessionID: UUID) throws
    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws
    func removeShotMetadata(propertyID: UUID, sessionID: UUID, originalFileIdentifiers: [String]) throws
}

struct LocalCapturedShotMetadataWriter: CapturedShotMetadataWriting {
    let store: LocalStore

    func persistCapturedShot(
        _ shot: ShotMetadata, propertyID: UUID, sessionID: UUID,
        captureProfile: CaptureProfile, replaceGuidedKey: Bool
    ) throws -> Int {
        try store.upsertShot(
            propertyID: propertyID, sessionID: sessionID, shot: shot,
            matchMode: replaceGuidedKey ? .replaceGuidedKey : .append
        )
        var updated = try store.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID)
        updated.captureProfile = captureProfile.rawValue
        try store.saveSessionMetadataAtomically(
            propertyID: propertyID, sessionID: sessionID, metadata: updated
        )
        return updated.shots.count
    }

    func upsertShotMetadata(_ shot: ShotMetadata) throws {
        try store.upsertShotMetadata(shot)
    }

    func appendRestoredShot(_ shot: ShotMetadata, propertyID: UUID, sessionID: UUID) throws {
        try store.upsertShot(propertyID: propertyID, sessionID: sessionID, shot: shot, matchMode: .append)
    }

    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws {
        try store.syncGuidedShotsToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, guidedShots: guidedShots
        )
    }

    func removeShotMetadata(propertyID: UUID, sessionID: UUID, originalFileIdentifiers: [String]) throws {
        try store.removeShotMetadata(
            propertyID: propertyID, sessionID: sessionID,
            originalFileIdentifiers: originalFileIdentifiers
        )
    }
}
