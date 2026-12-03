import Foundation

struct GuidedRetiredRestoreUseCase {
    let observationReader: any CapturedIssueObservationReading
    let metadataReader: any FlaggedAngleMetadataReading

    func restorableRows(
        from guidedShots: [GuidedShot],
        propertyID: UUID
    ) -> [GuidedShot] {
        let retiredRows = guidedShots.filter { $0.isRetired || $0.status == .retired }
        guard !retiredRows.isEmpty else { return [] }
        let observations = (try? observationReader.cameraObservations(propertyID: propertyID)) ?? []
        let issueLinkedGuidedShots = metadataReader.cameraLocalSessions(propertyID: propertyID)
            .flatMap { session -> [ShotMetadata] in
                guard let metadata = try? metadataReader.cameraSessionMetadata(
                    propertyID: propertyID,
                    sessionID: session.id
                ) else { return [] }
                return metadata.shots.filter { shot in
                    shot.isGuided && !LocalConflictRules.shotMetadataIsOrdinaryGuidedWork(shot)
                }
            }
        let promotionEvidence = LocalConflictRules.flaggedGuidedPromotionEvidence(
            observations: observations,
            issueLinkedGuidedShots: issueLinkedGuidedShots,
            includeResolved: true
        )
        return retiredRows.filter {
            LocalConflictRules.retiredGuidedShotIsRestorable(
                $0,
                promotionEvidence: promotionEvidence,
                retiredGuidedShots: retiredRows
            )
        }
    }
}
