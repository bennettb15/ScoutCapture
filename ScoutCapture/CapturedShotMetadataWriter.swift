import Foundation

/// Projects captured photo and Guided checklist data into local session JSON.
protocol CapturedShotMetadataWriting {
    func upsertShotMetadata(_ shot: ShotMetadata) throws
    func appendRestoredShot(_ shot: ShotMetadata, propertyID: UUID, sessionID: UUID) throws
    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws
}

struct LocalCapturedShotMetadataWriter: CapturedShotMetadataWriting {
    let store: LocalStore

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
}
