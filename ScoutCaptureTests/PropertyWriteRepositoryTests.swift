import XCTest
@testable import ScoutCapture

private final class EmptyPropertyWriterTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

private final class RecordingPropertyCatalogWriter: PropertyCatalogWriting {
    let store: LocalStore
    private(set) var createdIDs: [UUID] = []
    private(set) var updatedNames: [String] = []
    private(set) var deletedIDs: [UUID] = []

    init(store: LocalStore) { self.store = store }

    func createProperty(_ property: Property) throws -> Property {
        createdIDs.append(property.id)
        return try store.createProperty(property)
    }

    func updateProperty(_ property: Property) throws -> Property {
        updatedNames.append(property.name)
        return try store.updateProperty(property)
    }

    func deleteProperty(id: UUID) throws {
        deletedIDs.append(id)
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

@MainActor
private final class RecordingPropertyWriter: PropertyWriteRepository {
    private(set) var upserts: [PropertyWriteRecord] = []
    private(set) var captureProfileUpdates: [(UUID, String)] = []

    func insert(_ record: PropertyWriteRecord) async throws {
        upserts.append(record)
    }

    func upsert(_ record: PropertyWriteRecord) async throws {
        upserts.append(record)
    }

    func updateCaptureProfile(
        propertyID: UUID,
        organizationID: UUID,
        profile: String,
        updatedBy: UUID?,
        verify: Bool
    ) async throws -> [PropertyCaptureProfileWriteResult] {
        captureProfileUpdates.append((propertyID, profile))
        return []
    }

    func softDelete(propertyID: UUID) async throws {}
    func restore(propertyID: UUID) async throws {}
}

final class PropertyWriteRepositoryTests: XCTestCase {
    @MainActor
    func testCaptureProfileUpdateRequiresAndUsesPropertyWriter() async throws {
        let suite = "PropertyCaptureProfileWriter-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let propertyID = UUID(), orgID = UUID()
        let missing = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("missing")),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyWriterTestBundle(),
            disableCloudBackupForTests: true
        )
        defer { missing.shutdown() }
        do {
            try await missing._debugUpdatePropertyCaptureProfileForTests(
                propertyID: propertyID, orgID: orgID, profile: .residential
            )
            XCTFail("Expected missing property writer")
        } catch let error as AppState.RemoteWriteAdapterError {
            XCTAssertEqual(error, .missingPropertyWriter)
        }

        let writer = RecordingPropertyWriter()
        let injected = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("injected")),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyWriterTestBundle(),
            propertyWriteRepository: writer, disableCloudBackupForTests: true
        )
        defer { injected.shutdown() }
        try await injected._debugUpdatePropertyCaptureProfileForTests(
            propertyID: propertyID, orgID: orgID, profile: .commercial
        )
        XCTAssertEqual(writer.captureProfileUpdates.count, 1)
        XCTAssertEqual(writer.captureProfileUpdates.first?.0, propertyID)
        XCTAssertEqual(writer.captureProfileUpdates.first?.1, CaptureProfile.commercial.rawValue)
    }

    @MainActor
    func testLocalCreateEditAndArchiveUseInjectedPropertyWriter() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyWriteRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyWriteRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "shadow_write_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "supabase_property_read_enabled")

        let organizationID = UUID()
        let localStore = LocalStore(testStorageRootURL: root)
        try localStore.createOrganization(Organization(id: organizationID, name: "Test Org"))
        let writer = RecordingPropertyWriter()
        let catalogWriter = RecordingPropertyCatalogWriter(store: localStore)
        let appState = AppState(
            localStore: localStore,
            userDefaults: defaults,
            propertyCatalogWriter: catalogWriter,
            environment: [:],
            propertyWriteRepository: writer,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: organizationID, name: "Test Org", role: "owner")],
            activeOrganizationID: organizationID,
            ready: true
        )

        let created = try appState.createProperty(
            organizationID: organizationID,
            clientName: "Client",
            propertyName: "Original",
            address: "123 Main Street",
            street: "123 Main Street",
            city: "Austin",
            state: "TX",
            zip: "78701"
        )
        XCTAssertEqual(catalogWriter.createdIDs, [created.id])
        let createRecord = try await waitForRecord(writer) { $0.id == created.id && $0.name == "Original" }
        XCTAssertEqual(createRecord.organizationID, organizationID)
        XCTAssertEqual(createRecord.clientName, "Client")

        XCTAssertFalse(appState.updatePropertyContact(
            id: created.id,
            organizationID: organizationID,
            propertyName: "Edited",
            clientName: " ",
            address: "456 Oak Street",
            street: "456 Oak Street",
            city: "Austin",
            state: "TX",
            zip: "78701",
            clientPhone: nil,
            clientEmail: nil
        ))
        XCTAssertEqual(appState.properties.first(where: { $0.id == created.id })?.name, "Original")

        XCTAssertTrue(appState.updatePropertyContact(
            id: created.id,
            organizationID: organizationID,
            propertyName: "Edited",
            clientName: "Updated Client",
            address: "456 Oak Street",
            street: "456 Oak Street",
            city: "Austin",
            state: "TX",
            zip: "78701",
            clientPhone: "555-123-4567",
            clientEmail: "client@example.com"
        ))
        let editRecord = try await waitForRecord(writer) { $0.id == created.id && $0.name == "Edited" }
        XCTAssertEqual(editRecord.clientPhone, "5551234567")
        XCTAssertEqual(editRecord.city, "Austin")
        XCTAssertTrue(catalogWriter.updatedNames.contains("Edited"))

        appState._debugSetSyncDeltaEnvironmentForTests(
            activeOrganizationID: organizationID, clientConfigured: false
        )
        XCTAssertTrue(appState.setPropertyCaptureProfileDefault(
            propertyID: created.id, profile: .commercial
        ))
        for _ in 0..<100 where writer.captureProfileUpdates.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(writer.captureProfileUpdates.first?.0, created.id)
        XCTAssertEqual(writer.captureProfileUpdates.first?.1, CaptureProfile.commercial.rawValue)

        XCTAssertTrue(appState.setPropertyArchived(id: created.id, archived: true))
        let archiveRecord = try await waitForRecord(writer) { $0.id == created.id && $0.isArchived }
        XCTAssertEqual(archiveRecord.name, "Edited")
        XCTAssertTrue(catalogWriter.updatedNames.contains("Edited"))
    }

    @MainActor
    private func waitForRecord(
        _ writer: RecordingPropertyWriter,
        matching predicate: (PropertyWriteRecord) -> Bool
    ) async throws -> PropertyWriteRecord {
        for _ in 0..<100 {
            if let record = writer.upserts.first(where: predicate) { return record }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        throw NSError(domain: "PropertyWriteRepositoryTests", code: 1)
    }
}
