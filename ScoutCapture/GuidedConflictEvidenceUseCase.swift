import Foundation

struct GuidedConflictEvidenceUseCase {
    let observationReader: any CapturedIssueObservationReading
    let metadataReader: any FlaggedAngleMetadataReading

    func activeObservations(propertyID: UUID, fallback: [Observation]) -> [Observation] {
        ((try? observationReader.cameraObservations(propertyID: propertyID)) ?? fallback)
            .filter { $0.status == .active }
    }

    func suppressionEvidence(
        propertyID: UUID,
        observations: [Observation]
    ) -> LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence {
        let issueLinkedGuidedShots = metadataReader.cameraLocalSessions(propertyID: propertyID)
            .flatMap { session -> [ShotMetadata] in
                guard let metadata = try? metadataReader.cameraSessionMetadata(
                    propertyID: propertyID, sessionID: session.id
                ) else { return [] }
                return metadata.shots.filter { shot in
                    shot.isGuided && !LocalConflictRules.shotMetadataIsOrdinaryGuidedWork(shot)
                }
            }
        return LocalConflictRules.activeFlaggedGuidedSuppressionEvidence(
            observations: observations,
            issueLinkedGuidedShots: issueLinkedGuidedShots
        )
    }
}
