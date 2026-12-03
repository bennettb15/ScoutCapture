import Foundation

struct DraftCheckpointCandidate: Equatable {
    let propertyID: UUID
    let sessionID: UUID
}

struct DraftCheckpointDiscoveryUseCase {
    let sessionCatalogReader: any SessionCatalogReading

    func discover(
        properties: [Property],
        canAccessOrganization: (UUID?) -> Bool
    ) -> [DraftCheckpointCandidate] {
        var candidates: [DraftCheckpointCandidate] = []
        for property in properties {
            guard canAccessOrganization(property.orgId) else { continue }
            for session in (try? sessionCatalogReader.fetchSessions(propertyID: property.id)) ?? []
                where session.status == .draft && session.deletedAt == nil {
                candidates.append(DraftCheckpointCandidate(propertyID: property.id, sessionID: session.id))
            }
        }
        return candidates
    }
}
