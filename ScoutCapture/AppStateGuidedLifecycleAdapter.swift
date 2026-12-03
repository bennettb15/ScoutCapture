import Foundation

extension AppState: GuidedLifecycleStoring {
    var currentActorUserID: UUID? { authenticatedSupabaseUser?.id }

    func retireGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID,
        reason: String, retiredByUserID: UUID?
    ) throws -> GuidedShot {
        try cameraRetireGuidedShot(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: guidedShotID, reason: reason,
            retiredByUserID: retiredByUserID
        )
    }

    func restoreGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID
    ) throws -> GuidedShot {
        try cameraRestoreRetiredGuidedShot(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: guidedShotID
        )
    }

    func scheduleGuidedLifecycleWrite(
        propertyID: UUID, sessionID: UUID, guidedShot: GuidedShot, reason: String
    ) {
        scheduleGuidedLifecycleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID, sessionID: sessionID,
            guidedShot: guidedShot, reason: reason
        )
    }
}
