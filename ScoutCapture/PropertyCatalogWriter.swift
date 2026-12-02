import Foundation

/// Mutates the local property catalog independently of remote property writes.
protocol PropertyCatalogWriting {
    func createProperty(_ property: Property) throws -> Property
    func updateProperty(_ property: Property) throws -> Property
    func deleteProperty(id: UUID) throws
    func repairPropertyOrgIDForSessionSnapshotValidation(
        propertyID: UUID, canonicalOrgID: UUID, organizationName: String
    ) throws -> Property
}

struct LocalPropertyCatalogWriter: PropertyCatalogWriting {
    let store: LocalStore

    func createProperty(_ property: Property) throws -> Property {
        try store.createProperty(property)
    }

    func updateProperty(_ property: Property) throws -> Property {
        try store.updateProperty(property)
    }

    func deleteProperty(id: UUID) throws {
        try store.deleteProperty(id: id)
    }

    func repairPropertyOrgIDForSessionSnapshotValidation(
        propertyID: UUID, canonicalOrgID: UUID, organizationName: String
    ) throws -> Property {
        try store.repairPropertyOrgIDForSessionSnapshotValidation(
            propertyID: propertyID, canonicalOrgID: canonicalOrgID,
            organizationName: organizationName
        )
    }
}
