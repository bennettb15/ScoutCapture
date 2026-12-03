import Foundation

struct DraftCheckpointPropertyOrgRepairUseCase {
    let propertyCacheStore: any PropertyCacheStoring
    let propertyCatalogWriter: any PropertyCatalogWriting

    @discardableResult
    func repairIfNeeded(
        propertyID: UUID,
        canonicalOrganizationID: UUID,
        organizationName: String
    ) throws -> Bool {
        guard let persistedProperty = try propertyCacheStore.fetchProperties()
            .first(where: { $0.id == propertyID }),
              persistedProperty.orgId != canonicalOrganizationID else {
            return false
        }
        _ = try propertyCatalogWriter.repairPropertyOrgIDForSessionSnapshotValidation(
            propertyID: propertyID,
            canonicalOrgID: canonicalOrganizationID,
            organizationName: organizationName
        )
        return true
    }
}
