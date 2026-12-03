import Foundation

extension AppState: SessionActionsSummaryReading {
    func sessionActionsHasBaseline(propertyID: UUID) -> Bool {
        propertyHasBaseline(propertyID)
    }

    func sessionActionsMaterialCaptureCount(for session: Session) -> Int {
        materialDraftCaptureCount(for: session)
    }

    func sessionActionsCurrentShots(propertyID: UUID, sessionID: UUID) -> [ShotMetadata] {
        ((try? cameraSessionMetadata(propertyID: propertyID, sessionID: sessionID))?.shots ?? [])
            .filter { $0.sessionID == sessionID }
    }

    func sessionActionsPriorPhotoIdentities(propertyID: UUID, sessionID: UUID) -> FollowUpPhotoIdentities {
        let prior = fastRuntimePriorPhotoIdentities(
            propertyID: propertyID, currentSessionID: sessionID
        )
        return FollowUpPhotoIdentities(
            guidedShotKeys: prior.guidedShotKeys,
            guidedShotIDs: prior.guidedShotIDs,
            flaggedIssueIDs: prior.flaggedIssueIDs
        )
    }

    func sessionActionsGuidedReplacementShotIDs(
        propertyID: UUID, priorGuidedShotIDs: Set<UUID>
    ) -> Set<UUID> {
        fastRuntimeCurrentGuidedReplacementShotIDs(
            propertyID: propertyID, priorGuidedShotIDs: priorGuidedShotIDs
        )
    }
}
