import Foundation

/// Projects captured photo and Guided checklist data into local session JSON.
protocol CapturedShotMetadataWriting {
    func upsertShotMetadata(_ shot: ShotMetadata) throws
    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws
}

struct LocalCapturedShotMetadataWriter: CapturedShotMetadataWriting {
    let store: LocalStore

    func upsertShotMetadata(_ shot: ShotMetadata) throws {
        try store.upsertShotMetadata(shot)
    }

    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws {
        try store.syncGuidedShotsToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, guidedShots: guidedShots
        )
    }
}
