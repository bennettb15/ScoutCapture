import Foundation

extension AppState: FlaggedObservationFollowUpStoring {
    func saveObservation(_ observation: Observation) throws -> Observation {
        try cameraUpdateObservation(observation)
    }

    func syncSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation,
        shotID: UUID?, trade: String?, activeCaptureKind: String,
        updatedAt: Date
    ) throws {
        try cameraSyncFlaggedObservationToSessionMetadata(
            propertyID: propertyID,
            sessionID: sessionID,
            observation: observation,
            shotID: shotID,
            trade: trade,
            activeCaptureKind: activeCaptureKind,
            updatedAt: updatedAt
        )
    }

    func requestShotMetadataSync(
        propertyID: UUID, sessionID: UUID, shotID: UUID, reason: String
    ) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: reason
        )
    }
}
