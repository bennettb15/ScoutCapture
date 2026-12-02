import Foundation

/// Local organization and contact persistence, independent of tenant cloud access.
protocol OrganizationCatalogStoring {
    func createOrganization(_ organization: Organization) throws -> Organization
    func organizationContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact]
    func legacySessionContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact]
    func updateOrganizationContact(organizationID: UUID, contact: OrganizationContact) throws -> Organization
    func deleteOrganizationContact(organizationID: UUID, contactID: UUID) throws -> Organization
}

struct LocalOrganizationCatalogStore: OrganizationCatalogStoring {
    let store: LocalStore

    func createOrganization(_ organization: Organization) throws -> Organization {
        try store.createOrganization(organization)
    }

    func organizationContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact] {
        try store.organizationContacts(organizationID: organizationID, organizationName: organizationName)
    }

    func legacySessionContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact] {
        try store.legacySessionContacts(organizationID: organizationID, organizationName: organizationName)
    }

    func updateOrganizationContact(organizationID: UUID, contact: OrganizationContact) throws -> Organization {
        try store.updateOrganizationContact(organizationID: organizationID, contact: contact)
    }

    func deleteOrganizationContact(organizationID: UUID, contactID: UUID) throws -> Organization {
        try store.deleteOrganizationContact(organizationID: organizationID, contactID: contactID)
    }
}
