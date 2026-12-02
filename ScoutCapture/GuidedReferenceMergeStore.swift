import Foundation

/// Serialized local rows needed while reconciling cloud Guided references.
protocol GuidedReferenceMergeStoring: Sendable {
    func withSerializedAccess<T>(_ body: () throws -> T) throws -> T
    func fetchGuidedShotsForFastCapture(propertyID: UUID) throws -> [GuidedShot]
    func saveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws
    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL
}

struct LocalGuidedReferenceMergeStore: GuidedReferenceMergeStoring, @unchecked Sendable {
    let store: LocalStore

    func withSerializedAccess<T>(_ body: () throws -> T) throws -> T {
        try store.performFileIOSync(body)
    }

    func fetchGuidedShotsForFastCapture(propertyID: UUID) throws -> [GuidedShot] {
        try store.fetchGuidedShotsForFastCapture(propertyID: propertyID)
    }

    func saveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        try store.saveGuidedShots(shots, propertyID: propertyID)
    }

    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
    }

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        try store.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID)
    }
}
