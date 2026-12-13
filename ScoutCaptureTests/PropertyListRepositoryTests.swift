import XCTest
@testable import ScoutCapture

private final class EmptyPropertyListTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class PausedInitialPropertyListRepository: PropertyListRepository {
    let property: PropertyListRecord
    private(set) var fetchCount = 0
    private var resumeFirstFetch: CheckedContinuation<Void, Never>?

    init(property: PropertyListRecord) {
        self.property = property
    }

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        fetchCount += 1
        if fetchCount == 1 {
            await withCheckedContinuation { resumeFirstFetch = $0 }
        }
        return [property]
    }

    func countVisibleProperties(organizationID: UUID) async throws -> Int { 1 }

    func releaseFirstFetch() {
        resumeFirstFetch?.resume()
        resumeFirstFetch = nil
    }
}

@MainActor
private final class EmptyThenPopulatedPropertyListRepository: PropertyListRepository {
    let property: PropertyListRecord
    private(set) var fetchCount = 0

    init(property: PropertyListRecord) {
        self.property = property
    }

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        fetchCount += 1
        return fetchCount == 1 ? [] : [property]
    }

    func countVisibleProperties(organizationID: UUID) async throws -> Int { 1 }
}

@MainActor
private final class ConfirmedEmptyThenPopulatedPropertyListRepository: PropertyListRepository {
    let property: PropertyListRecord
    private(set) var fetchCount = 0

    init(property: PropertyListRecord) {
        self.property = property
    }

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        fetchCount += 1
        return fetchCount == 1 ? [] : [property]
    }

    func countVisibleProperties(organizationID: UUID) async throws -> Int { 0 }
}

@MainActor
private final class PausedEmptyCountPropertyListRepository: PropertyListRepository {
    private(set) var countRequested = false
    private var resumeCount: CheckedContinuation<Void, Never>?

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] { [] }

    func countVisibleProperties(organizationID: UUID) async throws -> Int {
        countRequested = true
        await withCheckedContinuation { resumeCount = $0 }
        return 0
    }

    func releaseCount() {
        resumeCount?.resume()
        resumeCount = nil
    }
}

final class PropertyListRepositoryTests: XCTestCase {
    @MainActor
    func testSupabaseRowDecodingStaysInsideAdapter() throws {
        let propertyID = UUID()
        let organizationID = UUID()
        let json = """
        {
          "id": "\(propertyID.uuidString)",
          "org_id": "\(organizationID.uuidString)",
          "folder_id": "folder-a",
          "capture_profile": "interior",
          "client_name": "Client",
          "client_email": null,
          "client_phone": null,
          "name": "Test property",
          "address_line1": "123 Main St",
          "city": "New York",
          "state": "NY",
          "postal_code": "10001",
          "baseline_session_id": null,
          "is_archived": false,
          "deleted_at": null,
          "created_at": "2023-11-14T22:13:20Z",
          "updated_at": "2023-11-14T22:13:20Z",
          "updated_by": null,
          "revision": 7
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let row = try decoder.decode(SupabasePropertyRow.self, from: Data(json.utf8))
        let record = row.propertyListRecord
        XCTAssertEqual(record.id, propertyID)
        XCTAssertEqual(record.orgID, organizationID)
        XCTAssertEqual(record.folderID, "folder-a")
        XCTAssertEqual(record.captureProfile, "interior")
        XCTAssertEqual(record.revision, 7)
    }

    @MainActor
    func testDecodesLegacyPropertyWithNullAddressFields() throws {
        let propertyID = UUID()
        let organizationID = UUID()
        let json = """
        {
          "id": "\(propertyID.uuidString)",
          "org_id": "\(organizationID.uuidString)",
          "name": "Sample Property",
          "address_line1": null,
          "city": null,
          "state": null,
          "postal_code": null,
          "is_archived": false,
          "created_at": "2023-11-14T22:13:20Z",
          "updated_at": "2023-11-14T22:13:20Z"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let record = try decoder.decode(SupabasePropertyRow.self, from: Data(json.utf8))
            .propertyListRecord
        XCTAssertEqual(record.id, propertyID)
        XCTAssertEqual(record.addressLine1, "")
        XCTAssertEqual(record.city, "")
        XCTAssertEqual(record.state, "")
        XCTAssertEqual(record.postalCode, "")
    }

    @MainActor
    func testInjectedRepositoryServesPropertyListWithoutSupabaseClient() async throws {
        let organizationID = UUID()
        let otherOrganizationID = UUID()
        let propertyID = UUID()
        let updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let record = PropertyListRecord(
            id: propertyID,
            orgID: organizationID,
            folderID: nil,
            captureProfile: "interior",
            clientName: "Client",
            clientEmail: nil,
            clientPhone: nil,
            name: "Test property",
            addressLine1: "123 Main St",
            city: "New York",
            state: "NY",
            postalCode: "10001",
            baselineSessionID: nil,
            isArchived: false,
            deletedAt: nil,
            createdAt: updatedAt,
            updatedAt: updatedAt,
            updatedBy: nil,
            revision: 1
        )
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyListRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyListRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyListTestBundle(),
            propertyListRepository: InMemoryPropertyListRepository(records: [record]),
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Test Org", role: "owner"
            )],
            activeOrganizationID: organizationID, ready: true
        )
        XCTAssertFalse(appState.supabaseConfiguration.isConfigured)
        XCTAssertTrue(appState._debugIsRemotePropertyRefreshEnabledForTests())

        let fetched = try await appState._debugFetchRemotePropertyListForTests(organizationID: organizationID)
        XCTAssertEqual(fetched.map(\.id), [propertyID])
        XCTAssertEqual(fetched.first?.captureProfile, "interior")
        let other = try await appState._debugFetchRemotePropertyListForTests(organizationID: otherOrganizationID)
        XCTAssertTrue(other.isEmpty)
    }

    @MainActor
    func testForegroundInitialLoadStaysWaitingUntilLookupCompletes() async throws {
        let organizationID = UUID()
        let propertyID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let repository = PausedInitialPropertyListRepository(property: PropertyListRecord(
            id: propertyID, orgID: organizationID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Test property", addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: timestamp,
            updatedAt: timestamp, updatedBy: nil, revision: 1
        ))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyListInitialLoadTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyListInitialLoadTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyListTestBundle(),
            propertyListRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Test Org", role: "owner"
            )],
            activeOrganizationID: organizationID, ready: true
        )

        let refresh = Task { await appState.refreshPropertiesAwaitingForegroundRefresh() }
        for _ in 0..<100 where repository.fetchCount < 1 {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(repository.fetchCount, 1)
        XCTAssertEqual(appState.initialPropertyListLoadState, .waiting)
        XCTAssertTrue(appState.properties.isEmpty)
        XCTAssertNil(appState.verifiedPropertyListSnapshot)

        repository.releaseFirstFetch()
        await refresh.value
        XCTAssertEqual(appState.initialPropertyListLoadState, .loaded)
        XCTAssertEqual(appState.activeProperties().map(\.id), [propertyID])
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.organizationID, organizationID)
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.propertyIDs, [propertyID])
    }

    @MainActor
    func testForegroundInitialLoadStaysWaitingUntilEmptyCountCompletes() async throws {
        let organizationID = UUID()
        let repository = PausedEmptyCountPropertyListRepository()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyListEmptyCountTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyListEmptyCountTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyListTestBundle(),
            propertyListRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Empty Org", role: "owner"
            )],
            activeOrganizationID: organizationID, ready: true
        )

        let refresh = Task { await appState.refreshPropertiesAwaitingForegroundRefresh() }
        for _ in 0..<100 where !repository.countRequested {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(repository.countRequested)
        XCTAssertEqual(appState.initialPropertyListLoadState, .waiting)
        XCTAssertTrue(appState.properties.isEmpty)
        XCTAssertNil(appState.verifiedPropertyListSnapshot)

        repository.releaseCount()
        await refresh.value
        XCTAssertEqual(appState.initialPropertyListLoadState, .loaded)
        XCTAssertTrue(appState.properties.isEmpty)
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.organizationID, organizationID)
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.propertyIDs, [])
    }

    @MainActor
    func testEmptyBackgroundRefreshCannotFinishFirstLoadBeforeForegroundPropertyArrives() async throws {
        let organizationID = UUID()
        let propertyID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let repository = EmptyThenPopulatedPropertyListRepository(property: PropertyListRecord(
            id: propertyID, orgID: organizationID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Test property", addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: timestamp,
            updatedAt: timestamp, updatedBy: nil, revision: 1
        ))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyListBackgroundRaceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyListBackgroundRaceTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyListTestBundle(),
            propertyListRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Test Org", role: "owner"
            )],
            activeOrganizationID: organizationID, ready: true
        )

        await appState._debugRunBackgroundRemotePropertyRefreshForTests()
        XCTAssertEqual(repository.fetchCount, 1)
        XCTAssertEqual(appState.initialPropertyListLoadState, .waiting)
        XCTAssertTrue(appState.properties.isEmpty)
        XCTAssertNil(appState.verifiedPropertyListSnapshot)

        await appState.refreshPropertiesAwaitingForegroundRefresh()
        XCTAssertEqual(repository.fetchCount, 2)
        XCTAssertEqual(appState.initialPropertyListLoadState, .loaded)
        XCTAssertEqual(appState.activeProperties().map(\.id), [propertyID])
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.propertyIDs, [propertyID])
    }

    @MainActor
    func testConfirmedEmptyThenPopulatedStartupDoesNotConfirmTransientEmptyScreen() async throws {
        let organizationID = UUID()
        let propertyID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let repository = ConfirmedEmptyThenPopulatedPropertyListRepository(property: PropertyListRecord(
            id: propertyID, orgID: organizationID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Test property", addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: timestamp,
            updatedAt: timestamp, updatedBy: nil, revision: 1
        ))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PropertyListTransientEmptyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PropertyListTransientEmptyTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:], bundle: EmptyPropertyListTestBundle(),
            propertyListRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Test Org", role: "owner"
            )],
            activeOrganizationID: organizationID, ready: true
        )

        await appState.refreshPropertiesAwaitingForegroundRefresh()
        XCTAssertEqual(appState.initialPropertyListLoadState, .loaded)
        let firstResult = try XCTUnwrap(appState.verifiedPropertyListSnapshot)
        XCTAssertTrue(firstResult.propertyIDs.isEmpty)
        let firstCandidate = InitialEmptyPropertyListPresentation.Candidate(
            organizationID: organizationID, resultID: firstResult.resultID
        )
        var presentation = InitialEmptyPropertyListPresentation()
        presentation.observe(firstCandidate)
        XCTAssertFalse(presentation.allowsEmpty(firstCandidate))

        await appState.refreshPropertiesAwaitingForegroundRefresh()
        XCTAssertEqual(appState.activeProperties().map(\.id), [propertyID])
        XCTAssertEqual(appState.verifiedPropertyListSnapshot?.propertyIDs, [propertyID])
        presentation.observe(nil)
        presentation.confirm(firstCandidate)
        XCTAssertFalse(presentation.allowsEmpty(firstCandidate))

        let trueEmptyCandidate = InitialEmptyPropertyListPresentation.Candidate(
            organizationID: organizationID, resultID: UUID()
        )
        presentation.observe(trueEmptyCandidate)
        presentation.confirm(trueEmptyCandidate)
        XCTAssertTrue(presentation.allowsEmpty(trueEmptyCandidate))
    }
}
