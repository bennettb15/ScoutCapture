import Foundation

struct FollowUpPhotoIdentities {
    let guidedShotKeys: Set<String>
    let guidedShotIDs: Set<UUID>
    let flaggedIssueIDs: Set<UUID>
}

protocol SessionActionsSummaryReading {
    func sessionActionsHasBaseline(propertyID: UUID) -> Bool
    func sessionActionsMaterialCaptureCount(for session: Session) -> Int
    func sessionActionsCurrentShots(propertyID: UUID, sessionID: UUID) -> [ShotMetadata]
    func sessionActionsPriorPhotoIdentities(propertyID: UUID, sessionID: UUID) -> FollowUpPhotoIdentities
    func sessionActionsGuidedReplacementShotIDs(
        propertyID: UUID, priorGuidedShotIDs: Set<UUID>
    ) -> Set<UUID>
}

struct SessionActionsSummaryUseCase {
    let reader: any SessionActionsSummaryReading

    func summary(
        for session: Session,
        propertyID: UUID,
        guidedRemainingCount: Int,
        flaggedRemainingCount: Int,
        hasPendingSelectedPhoto: Bool
    ) -> SessionActionsSummary {
        let captureCount = reader.sessionActionsMaterialCaptureCount(for: session)
        var retakenCount = 0
        if session.fullDocumentationMode == .followUp {
            let identities = reader.sessionActionsPriorPhotoIdentities(
                propertyID: propertyID, sessionID: session.id
            )
            let replacementIDs = reader.sessionActionsGuidedReplacementShotIDs(
                propertyID: propertyID, priorGuidedShotIDs: identities.guidedShotIDs
            )
            retakenCount = FollowUpPhotoCountPolicy.retakenCount(
                shots: reader.sessionActionsCurrentShots(
                    propertyID: propertyID, sessionID: session.id
                ),
                guidedReplacementShotIDs: replacementIDs,
                priorFlaggedIssueIDs: identities.flaggedIssueIDs,
                priorGuidedShotKeys: identities.guidedShotKeys
            )
        }

        return SessionActionsSummary(
            guidedRemainingCount: guidedRemainingCount,
            flaggedRemainingCount: flaggedRemainingCount,
            hasBaseline: reader.sessionActionsHasBaseline(propertyID: propertyID),
            currentSessionCaptureCount: captureCount,
            addedPhotoCount: max(0, captureCount - retakenCount),
            retakenPhotoCount: retakenCount,
            isSessionSealed: session.isSealed,
            firstDeliveredAt: session.firstDeliveredAt,
            reExportExpiresAt: session.reExportExpiresAt,
            reExportEligibleNow: false,
            sessionType: session.sessionType,
            fullDocumentationMode: session.fullDocumentationMode,
            hasPendingSelectedPhoto: hasPendingSelectedPhoto
        )
    }
}
