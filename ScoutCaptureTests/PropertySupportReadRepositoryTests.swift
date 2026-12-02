import XCTest
@testable import ScoutCapture

private enum PropertyReaderTestError: Error { case unexpectedCall }

private final class EmptyPropertyReaderTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class FakePropertySupportReadRepository: PropertySupportReadRepository {
    let expectedPropertyID: UUID
    let expectedOrganizationID: UUID
    let record: RemotePropertyFreshnessRecord
    private(set) var freshnessCalls = 0
    var existingProperty: Bool?
    var recentlyDeletedRows: [RecentlyDeletedPropertyRecord] = []

    init(propertyID: UUID, organizationID: UUID, record: RemotePropertyFreshnessRecord) {
        expectedPropertyID = propertyID
        expectedOrganizationID = organizationID
        self.record = record
    }

    func freshness(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyFreshnessRecord? {
        guard propertyID == expectedPropertyID, organizationID == expectedOrganizationID else {
            throw PropertyReaderTestError.unexpectedCall
        }
        freshnessCalls += 1
        return record
    }
    func deltas(organizationID: UUID, updatedAfter: Date?) async throws -> [RemotePropertyDeltaRecord] { throw PropertyReaderTestError.unexpectedCall }
    func shadowTimestamp(propertyID: UUID, organizationID: UUID) async throws -> Date? { throw PropertyReaderTestError.unexpectedCall }
    func divergence(organizationID: UUID) async throws -> [DivergenceRemotePropertyRecord] { throw PropertyReaderTestError.unexpectedCall }
    func canonical(organizationID: UUID, propertyID: UUID) async throws -> [CanonicalReadRemotePropertyRecord] { throw PropertyReaderTestError.unexpectedCall }
    func activeParent(propertyID: UUID) async throws -> SessionSnapshotRemotePropertyPreflightRow? { throw PropertyReaderTestError.unexpectedCall }
    func exists(propertyID: UUID, organizationID: UUID) async throws -> Bool {
        guard propertyID == expectedPropertyID,
              organizationID == expectedOrganizationID,
              let existingProperty else { throw PropertyReaderTestError.unexpectedCall }
        return existingProperty
    }
    func identities(organizationID: UUID) async throws -> [RemotePropertyIdentityRecord] { throw PropertyReaderTestError.unexpectedCall }
    func identity(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyIdentityRecord? { throw PropertyReaderTestError.unexpectedCall }
    func delta(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyDeltaRecord? { throw PropertyReaderTestError.unexpectedCall }
    func propertyIDs(organizationID: UUID) async throws -> Set<UUID> { throw PropertyReaderTestError.unexpectedCall }
    func captureProfile(propertyID: UUID, organizationID: UUID) async throws -> PropertyCaptureProfileReadRecord? {
        guard propertyID == expectedPropertyID,
              organizationID == expectedOrganizationID else { throw PropertyReaderTestError.unexpectedCall }
        return nil
    }
    func baselineSessionID(propertyID: UUID, organizationID: UUID) async throws -> UUID? { throw PropertyReaderTestError.unexpectedCall }
    func recentlyDeleted(organizationID: UUID) async throws -> [RecentlyDeletedPropertyRecord] {
        guard organizationID == expectedOrganizationID else { throw PropertyReaderTestError.unexpectedCall }
        return recentlyDeletedRows
    }
}

@MainActor
final class PropertySupportReadRepositoryTests: XCTestCase {
    func testRecentlyDeletedUsesInjectedReaderWithoutConcreteClient() async throws {
        let propertyID = UUID(), organizationID = UUID()
        let deletedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID, organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: deletedAt,
                revision: 1, deletedAt: deletedAt, isArchived: false, captureProfile: nil
            )
        )
        reader.recentlyDeletedRows = [RecentlyDeletedPropertyRecord(
            id: propertyID, orgID: organizationID, name: "Deleted test property",
            clientName: nil, addressLine1: nil, addressLine2: nil,
            city: nil, state: nil, postalCode: nil, countryCode: nil,
            isArchived: false, deletedAt: deletedAt, updatedAt: deletedAt, revision: 1
        )]
        let suite = "PropertySupportReadRepositoryTests-deleted-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: organizationID, clientConfigured: false
        )

        let rows = try await app.fetchRecentlyDeletedPropertiesRemote()
        XCTAssertEqual(rows.map(\.id), [propertyID])
        XCTAssertEqual(rows.map(\.name), ["Deleted test property"])
    }
    func testCaptureProfileBackfillRequiresSessionReaderOnlyForSessionLookup() async throws {
        let propertyID = UUID(), organizationID = UUID()
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID, organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: Date(),
                revision: 1, deletedAt: nil, isArchived: false, captureProfile: nil
            )
        )
        let suite = "PropertySupportReadRepositoryTests-profile-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let propertyOnly = try await app._debugFetchCaptureProfileBackfillStateForTests(
            orgID: organizationID, propertyID: propertyID, sessionID: nil
        )
        XCTAssertFalse(propertyOnly.propertyRowExists)
        do {
            _ = try await app._debugFetchCaptureProfileBackfillStateForTests(
                orgID: organizationID, propertyID: propertyID, sessionID: UUID()
            )
            XCTFail("Expected missing session reader")
        } catch let error as AppState.CaptureProfileBackfillReadError {
            XCTAssertEqual(error, .missingSessionReader)
        }
    }

    func testMediaParentRowsRequirePropertyAndSessionReaders() async throws {
        let propertyID = UUID(), organizationID = UUID(), sessionID = UUID()
        let suite = "PropertySupportReadRepositoryTests-media-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)

        let missingPropertyReader = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("missing-property")),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            disableCloudBackupForTests: true
        )
        defer { missingPropertyReader.shutdown() }
        do {
            try await missingPropertyReader._debugEnsureMediaParentReadersForTests(
                orgID: organizationID, propertyID: propertyID, sessionID: sessionID
            )
            XCTFail("Expected missing property reader")
        } catch let error as AppState.MediaParentRowError {
            XCTAssertEqual(error, .missingPropertyReader)
        }

        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID, organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: Date(),
                revision: 1, deletedAt: nil, isArchived: false, captureProfile: nil
            )
        )
        reader.existingProperty = true
        let missingSessionReader = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("missing-session")),
            userDefaults: defaults, environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader, disableCloudBackupForTests: true
        )
        defer { missingSessionReader.shutdown() }
        do {
            try await missingSessionReader._debugEnsureMediaParentReadersForTests(
                orgID: organizationID, propertyID: propertyID, sessionID: sessionID
            )
            XCTFail("Expected missing session reader")
        } catch let error as AppState.MediaParentRowError {
            XCTAssertEqual(error, .missingSessionReader)
        }
    }

    func testSyncDeltaRequiresSessionReaderBeforeFetchingProperties() async throws {
        let propertyID = UUID(), organizationID = UUID()
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID,
            organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: Date(),
                revision: 1, deletedAt: nil, isArchived: false, captureProfile: nil
            )
        )
        let suite = "PropertySupportReadRepositoryTests-sync-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        do {
            try await app._debugFetchSyncDeltaForTests(orgID: organizationID)
            XCTFail("Expected a missing session reader error")
        } catch let error as AppState.SyncDeltaReadError {
            XCTAssertEqual(error, .missingSessionReader)
        }
    }

    func testSnapshotPreflightRequiresSessionReaderBeforeFetchingProperty() async throws {
        let propertyID = UUID(), organizationID = UUID(), sessionID = UUID()
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID,
            organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: Date(),
                revision: 1, deletedAt: nil, isArchived: false, captureProfile: nil
            )
        )
        let suite = "PropertySupportReadRepositoryTests-snapshot-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        do {
            try await app._debugSessionSnapshotRemoteParentPreflightForTests(
                orgID: organizationID, propertyID: propertyID, sessionID: sessionID
            )
            XCTFail("Expected a missing session reader error")
        } catch let error as AppState.SessionSnapshotUploadError {
            XCTAssertEqual(error, .missingSessionReader)
        }
    }

    func testRemoteDiagnosticsRequireSessionAndShotReaders() async throws {
        let propertyID = UUID(), organizationID = UUID()
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID,
            organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: Date(),
                revision: 1, deletedAt: nil, isArchived: false, captureProfile: nil
            )
        )
        let suite = "PropertySupportReadRepositoryTests-diagnostics-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetSyncDeltaEnvironmentForTests(
            activeOrganizationID: organizationID, ready: true, clientConfigured: false
        )

        let availability = await app._debugRemoteDiagnosticReadersAvailableForTests(orgID: organizationID)
        XCTAssertFalse(availability.0)
        XCTAssertFalse(availability.1)
        XCTAssertFalse(availability.2)
    }

    func testInjectedReaderSuppliesPropertyFreshnessWithoutSupabase() async throws {
        let propertyID = UUID(), organizationID = UUID()
        let updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let reader = FakePropertySupportReadRepository(
            propertyID: propertyID,
            organizationID: organizationID,
            record: RemotePropertyFreshnessRecord(
                id: propertyID, orgID: organizationID, updatedAt: updatedAt,
                revision: 9, deletedAt: nil, isArchived: false, captureProfile: "interior"
            )
        )
        let suite = "PropertySupportReadRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyReaderTestBundle(),
            propertySupportReadRepository: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let result = try await app._debugFetchPropertyFreshnessForTests(
            propertyID: propertyID, organizationID: organizationID
        )
        XCTAssertEqual(result?.propertyID, propertyID)
        XCTAssertEqual(result?.orgID, organizationID)
        XCTAssertEqual(result?.updatedAt, updatedAt)
        XCTAssertEqual(result?.revision, 9)
        XCTAssertEqual(result?.captureProfile, "interior")
        XCTAssertEqual(reader.freshnessCalls, 1)
    }
}
