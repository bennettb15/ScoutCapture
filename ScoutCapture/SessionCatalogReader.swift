import Foundation

/// Local session index reads used by AppState. The cache-build read preserves
/// deleted rows; the normal read returns visible rows and may recover captures.
protocol SessionCatalogReading {
    func fetchSessions(propertyID: UUID) throws -> [Session]
    func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session]
}

struct LocalSessionCatalogReader: SessionCatalogReading {
    let store: LocalStore

    func fetchSessions(propertyID: UUID) throws -> [Session] {
        try store.fetchSessions(propertyID: propertyID)
    }

    func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session] {
        try store.fetchSessionsForCacheBuild(propertyID: propertyID)
    }
}
