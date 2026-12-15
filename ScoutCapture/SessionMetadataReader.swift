import Foundation

/// Reads recoverable local session JSON and discovers persisted session metadata files.
protocol SessionMetadataReading {
    func loadSessionMetadata(propertyID: UUID, sessionID: UUID, observations: [Observation]?) throws -> SessionMetadata
    func loadSessionMetadataSnapshot(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID]
}

extension SessionMetadataReading {
    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        try loadSessionMetadata(propertyID: propertyID, sessionID: sessionID, observations: nil)
    }

    func loadSessionMetadataSnapshot(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        try loadSessionMetadata(propertyID: propertyID, sessionID: sessionID)
    }
}

struct LocalSessionMetadataReader: SessionMetadataReading {
    let store: LocalStore

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID, observations: [Observation]?) throws -> SessionMetadata {
        try store.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID, observations: observations)
    }

    func loadSessionMetadataSnapshot(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        try store.loadSessionMetadataSnapshot(propertyID: propertyID, sessionID: sessionID)
    }

    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID] {
        try store.fetchSessionMetadataIDs(propertyID: propertyID)
    }
}
