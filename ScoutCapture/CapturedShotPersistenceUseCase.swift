import Foundation

protocol CapturedShotPersisting {
    func cameraPersistCapturedShot(
        _ shot: ShotMetadata, propertyID: UUID, sessionID: UUID,
        captureProfile: CaptureProfile, replaceGuidedKey: Bool
    ) throws -> Int
    func scheduleInitialShotMetadataWrite(propertyID: UUID, sessionID: UUID, shotID: UUID)
    func refreshDraftBadgeAfterCapture(propertyID: UUID, sessionID: UUID)
    func promoteActiveCaptureLockAfterCapture()
    func uploadCapturedMedia(propertyID: UUID, sessionID: UUID, shotID: UUID)
}

struct CapturedShotPersistenceUseCase {
    let store: any CapturedShotPersisting

    @discardableResult
    func persist(
        _ metadata: ShotMetadata,
        captureProfile: CaptureProfile,
        replaceGuidedKey: Bool,
        onLocalSave: (Int) -> Void = { _ in }
    ) throws -> Int {
        let propertyID = metadata.propertyID
        let sessionID = metadata.sessionID
        let shotID = metadata.shotID
        let count = try store.cameraPersistCapturedShot(
            metadata, propertyID: propertyID, sessionID: sessionID,
            captureProfile: captureProfile, replaceGuidedKey: replaceGuidedKey
        )
        onLocalSave(count)
        store.scheduleInitialShotMetadataWrite(
            propertyID: propertyID, sessionID: sessionID, shotID: shotID
        )
        store.refreshDraftBadgeAfterCapture(propertyID: propertyID, sessionID: sessionID)
        store.promoteActiveCaptureLockAfterCapture()
        store.uploadCapturedMedia(propertyID: propertyID, sessionID: sessionID, shotID: shotID)
        return count
    }
}
