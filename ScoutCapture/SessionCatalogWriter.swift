import Foundation

/// Local session-index writes, independent of the remote session writer.
protocol SessionCatalogWriting {
    @discardableResult
    func upsertSession(_ session: Session) throws -> Session
    func deleteSession(id: UUID, propertyID: UUID) throws
    func deleteSessionCascade(id: UUID, propertyID: UUID) throws
}

struct LocalSessionCatalogWriter: SessionCatalogWriting {
    let store: LocalStore

    @discardableResult
    func upsertSession(_ session: Session) throws -> Session {
        try store.upsertSession(session)
    }

    func deleteSession(id: UUID, propertyID: UUID) throws {
        try store.deleteSession(id: id, propertyID: propertyID)
    }

    func deleteSessionCascade(id: UUID, propertyID: UUID) throws {
        try store.deleteSessionCascade(id: id, propertyID: propertyID)
    }
}
