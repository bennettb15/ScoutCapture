import Foundation

/// Resolves the organization attached to a snapshot without depending on a particular local store.
struct SessionSnapshotUploadOrganizationResolver {
    let metadataReader: any SessionMetadataReading
    let propertyCacheStore: any PropertyCacheStoring

    func organizationID(for session: Session) -> UUID? {
        if let metadata = try? metadataReader.loadSessionMetadata(
            propertyID: session.propertyID, sessionID: session.id
        ), let orgID = metadata.orgID {
            return orgID
        }
        return (try? propertyCacheStore.fetchProperties())?
            .first(where: { $0.id == session.propertyID })?.orgId
    }
}
