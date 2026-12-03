import Foundation

protocol GuidedChecklistPersisting {
    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws
}

struct GuidedChecklistPersistenceUseCase {
    let store: any GuidedChecklistPersisting

    func saveNormalized(
        _ guidedShots: [GuidedShot], propertyID: UUID, activeSessionID: UUID?
    ) throws -> [GuidedShot] {
        let normalized = GuidedAnglePolicy.normalizedWithStableAngles(guidedShots)
        try store.cameraSaveGuidedShots(normalized, propertyID: propertyID)
        syncIfPersisted(normalized, propertyID: propertyID, sessionID: activeSessionID)
        return normalized
    }

    func syncIfPersisted(
        _ guidedShots: [GuidedShot], propertyID: UUID, sessionID: UUID?
    ) {
        guard let sessionID,
              store.cameraLocalSessions(propertyID: propertyID).contains(where: { $0.id == sessionID }) else {
            return
        }
        try? store.cameraSyncGuidedShotsToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, guidedShots: guidedShots
        )
    }
}
