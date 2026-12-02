import Foundation

/// Persists local session JSON independently of its metadata read and shot update paths.
protocol SessionMetadataWriting {
    func ensureSessionMetadata(for session: Session) throws
    func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws
}

struct LocalSessionMetadataWriter: SessionMetadataWriting {
    let store: LocalStore

    func ensureSessionMetadata(for session: Session) throws {
        try store.ensureSessionMetadata(for: session)
    }

    func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        try store.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: sessionID, metadata: metadata)
    }
}
