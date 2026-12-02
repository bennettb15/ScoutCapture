import Foundation

/// Persists local session JSON independently of its metadata read and shot update paths.
protocol SessionMetadataWriting {
    func ensureSessionMetadata(for session: Session) throws
    func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws
    func syncFlaggedObservationUpdateToSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation, shotID: UUID?,
        trade: String?, activeCaptureKind: String, updatedAt: Date
    ) throws
}

struct LocalSessionMetadataWriter: SessionMetadataWriting {
    let store: LocalStore

    func ensureSessionMetadata(for session: Session) throws {
        try store.ensureSessionMetadata(for: session)
    }

    func syncFlaggedObservationUpdateToSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation, shotID: UUID?,
        trade: String?, activeCaptureKind: String, updatedAt: Date
    ) throws {
        _ = try store.syncFlaggedObservationUpdateToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, observation: observation,
            shotID: shotID, trade: trade, activeCaptureKind: activeCaptureKind, updatedAt: updatedAt
        )
    }

    func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        try store.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: sessionID, metadata: metadata)
    }
}
