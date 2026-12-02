import Foundation

/// Resolves local session JSON and original-media paths, including legacy root fallback.
protocol SessionFileLocating {
    func sessionsFolderURL(propertyID: UUID) -> URL
    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL
    func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL
    func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL
    func resolveSessionRelativeFileURL(propertyID: UUID, sessionID: UUID, relativePath: String) -> URL?
}

struct LocalSessionFileLocator: SessionFileLocating {
    let store: LocalStore

    func sessionsFolderURL(propertyID: UUID) -> URL {
        store.sessionsFolderURL(propertyID: propertyID)
    }

    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
    }

    func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.sessionJSONURL(propertyID: propertyID, sessionID: sessionID)
    }

    func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
    }

    func resolveSessionRelativeFileURL(propertyID: UUID, sessionID: UUID, relativePath: String) -> URL? {
        store.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: relativePath
        )
    }
}
