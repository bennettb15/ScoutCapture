import Foundation

protocol SyncDeltaReading {
    func fetch(
        organizationID: UUID,
        propertyCursor: Date?,
        sessionCursor: Date?
    ) async throws -> ([RemotePropertyDeltaRecord], [RemoteSessionDeltaRecord])
}

struct RepositorySyncDeltaReader: SyncDeltaReading {
    let properties: any PropertySupportReadRepository
    let sessions: any SessionReadRepository

    func fetch(
        organizationID: UUID,
        propertyCursor: Date?,
        sessionCursor: Date?
    ) async throws -> ([RemotePropertyDeltaRecord], [RemoteSessionDeltaRecord]) {
        async let propertyRows = properties.deltas(
            organizationID: organizationID, updatedAfter: propertyCursor
        )
        async let sessionRows = sessions.delta(
            organizationID: organizationID, updatedAfter: sessionCursor
        )
        return try await (propertyRows, sessionRows)
    }
}
