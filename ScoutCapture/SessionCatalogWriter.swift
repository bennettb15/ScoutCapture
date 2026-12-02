import Foundation

/// Local session-index writes, independent of the remote session writer.
protocol SessionCatalogWriting {
    @discardableResult
    func upsertSession(_ session: Session) throws -> Session
}

struct LocalSessionCatalogWriter: SessionCatalogWriting {
    let store: LocalStore

    @discardableResult
    func upsertSession(_ session: Session) throws -> Session {
        try store.upsertSession(session)
    }
}
