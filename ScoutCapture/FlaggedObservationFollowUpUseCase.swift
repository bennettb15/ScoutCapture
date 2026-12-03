import Foundation

protocol FlaggedObservationFollowUpStoring {
    func saveObservation(_ observation: Observation) throws -> Observation
    func syncSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation,
        shotID: UUID?, trade: String?, activeCaptureKind: String,
        updatedAt: Date
    ) throws
    func requestShotMetadataSync(
        propertyID: UUID, sessionID: UUID, shotID: UUID,
        reason: String
    )
}

struct FlaggedObservationFollowUpUseCase {
    let store: any FlaggedObservationFollowUpStoring

    /// An observation save is durable even when the secondary metadata sync fails.
    func persist(
        _ observation: Observation,
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        trade: String,
        isRetake: Bool,
        syncReason: String
    ) throws -> Observation {
        let persisted = try store.saveObservation(observation)
        do {
            try store.syncSessionMetadata(
                propertyID: propertyID,
                sessionID: sessionID,
                observation: persisted,
                shotID: shotID,
                trade: trade,
                activeCaptureKind: isRetake ? "retake" : "follow_up_capture",
                updatedAt: Date()
            )
            store.requestShotMetadataSync(
                propertyID: propertyID,
                sessionID: sessionID,
                shotID: shotID,
                reason: syncReason
            )
        } catch {
            // The observation itself was saved. The caller can finish the camera decision.
        }
        return persisted
    }
}
