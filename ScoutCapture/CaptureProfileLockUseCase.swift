import Foundation

protocol CaptureProfileActivityReading {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func localObservations(propertyID: UUID) -> [Observation]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
}

struct CaptureProfileLockUseCase {
    let reader: any CaptureProfileActivityReading

    func isUnlockAllowed(
        propertyID: UUID,
        currentSessionID: UUID,
        currentMetadata: SessionMetadata
    ) -> Bool {
        let observations = reader.localObservations(propertyID: propertyID)
        return !reader.cameraLocalSessions(propertyID: propertyID).contains { session in
            let metadata = session.id == currentSessionID
                ? currentMetadata
                : try? reader.cameraSessionMetadata(
                    propertyID: propertyID, sessionID: session.id
                )
            return CaptureProfileLockPolicy.hasLockingActivity(
                in: session, metadata: metadata, observations: observations
            )
        }
    }
}
