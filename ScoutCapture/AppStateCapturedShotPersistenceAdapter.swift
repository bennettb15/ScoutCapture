import Foundation

extension AppState: CapturedShotPersisting {
    func scheduleInitialShotMetadataWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: "initial_capture",
            allowInsert: true
        )
    }

    func refreshDraftBadgeAfterCapture(propertyID: UUID, sessionID: UUID) {
        refreshCurrentSessionDraftBadgeAfterCapture(
            propertyID: propertyID,
            sessionID: sessionID,
            reason: "initial_capture_local_badge"
        )
    }

    func promoteActiveCaptureLockAfterCapture() {
        promoteCurrentSessionToActiveCaptureLockIfNeeded(reason: "initial_capture")
    }

    func uploadCapturedMedia(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        uploadOperationalMediaIfNeeded(
            propertyID: propertyID, sessionID: sessionID, shotID: shotID
        )
    }
}
