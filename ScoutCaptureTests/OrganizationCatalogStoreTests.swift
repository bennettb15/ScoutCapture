import XCTest
@testable import ScoutCapture

private final class RecordingOrganizationCatalogStore: OrganizationCatalogStoring {
    let store: LocalStore
    private(set) var createdIDs: [UUID] = []
    private(set) var contactReadIDs: [UUID] = []
    private(set) var updatedContactIDs: [UUID] = []
    private(set) var deletedContactIDs: [UUID] = []

    init(store: LocalStore) { self.store = store }

    func createOrganization(_ organization: Organization) throws -> Organization {
        createdIDs.append(organization.id)
        return try store.createOrganization(organization)
    }

    func organizationContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact] {
        contactReadIDs.append(organizationID)
        return try store.organizationContacts(organizationID: organizationID, organizationName: organizationName)
    }

    func legacySessionContacts(organizationID: UUID, organizationName: String?) throws -> [OrganizationContact] {
        try store.legacySessionContacts(organizationID: organizationID, organizationName: organizationName)
    }

    func updateOrganizationContact(organizationID: UUID, contact: OrganizationContact) throws -> Organization {
        updatedContactIDs.append(contact.id)
        return try store.updateOrganizationContact(organizationID: organizationID, contact: contact)
    }

    func deleteOrganizationContact(organizationID: UUID, contactID: UUID) throws -> Organization {
        deletedContactIDs.append(contactID)
        return try store.deleteOrganizationContact(organizationID: organizationID, contactID: contactID)
    }
}

@MainActor
final class OrganizationCatalogStoreTests: XCTestCase {
    func testLocalOrganizationContactLifecycleUsesInjectedStore() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrganizationCatalog-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "OrganizationCatalog-(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let localStore = LocalStore(testStorageRootURL: root)
        let catalog = RecordingOrganizationCatalogStore(store: localStore)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            organizationCatalogStore: catalog,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let organization = try XCTUnwrap(app.createOrganization(name: "Test Org"))
        XCTAssertEqual(catalog.createdIDs, [organization.id])
        XCTAssertTrue(app.organizationContacts(for: organization.id).isEmpty)
        XCTAssertEqual(catalog.contactReadIDs, [organization.id])

        let contact = OrganizationContact(name: "Test Contact", email: "contact@example.com")
        XCTAssertTrue(app.updateOrganizationContact(organizationID: organization.id, contact: contact))
        XCTAssertEqual(catalog.updatedContactIDs, [contact.id])
        XCTAssertEqual(try localStore.organizationContacts(
            organizationID: organization.id, organizationName: organization.name
        ).map(\.id), [contact.id])

        XCTAssertTrue(app.deleteOrganizationContact(organizationID: organization.id, contactID: contact.id))
        XCTAssertEqual(catalog.deletedContactIDs, [contact.id])
        XCTAssertTrue(try localStore.organizationContacts(
            organizationID: organization.id, organizationName: organization.name
        ).isEmpty)
    }
}
