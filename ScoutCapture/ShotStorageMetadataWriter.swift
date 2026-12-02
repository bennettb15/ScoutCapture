import Foundation

/// Updates local upload and recovery fields on a captured shot.
protocol ShotStorageMetadataWriting {
    func updateShotStorageMetadata(
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        update: (inout ShotMetadata) -> Void
    ) throws
}

struct LocalShotStorageMetadataWriter: ShotStorageMetadataWriting {
    let store: LocalStore

    func updateShotStorageMetadata(
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        update: (inout ShotMetadata) -> Void
    ) throws {
        try store.updateShotStorageMetadata(
            propertyID: propertyID, sessionID: sessionID, shotID: shotID, update: update
        )
    }
}
