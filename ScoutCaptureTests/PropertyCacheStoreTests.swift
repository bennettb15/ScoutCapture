import XCTest
@testable import ScoutCapture

private final class RecordingPropertyCacheStore: PropertyCacheStoring {
    var property: Property
    let organization: Organization
    private(set) var propertyReads = 0
    private(set) var organizationReads = 0
    private(set) var fingerprintReads = 0

    init(property: Property, organization: Organization) {
        self.property = property
        self.organization = organization
    }

    func fetchProperties() throws -> [Property] {
        propertyReads += 1
        return [property]
    }

    func fetchOrganizations() throws -> [Organization] {
        organizationReads += 1
        return [organization]
    }

    func fetchHubIndex(downloadTimeout: TimeInterval) throws -> PropertyCacheSnapshot? { nil }
    func fetchLocalHubIndex() throws -> PropertyCacheSnapshot? { nil }
    func replace(properties: [Property], organizations: [Organization]) throws {}
    func fingerprint() -> String {
        fingerprintReads += 1
        return "injected-cache"
    }
}

private final class CameraBaselineSessionReader: SessionCatalogReading {
    let sessions: [Session]
    private(set) var reads = 0

    init(sessions: [Session]) { self.sessions = sessions }

    func fetchSessions(propertyID: UUID) throws -> [Session] {
        reads += 1
        return sessions.filter { $0.propertyID == propertyID }
    }

    func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session] { [] }
}

@MainActor
final class PropertyCacheStoreTests: XCTestCase {
    func testCameraBaselineUsesInjectedCatalogs() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("CameraBaselineBridge-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "CameraBaselineBridge-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let organization = Organization(name: "Baseline Test")
        let property = Property(orgId: organization.id, name: "Baseline Property")
        let cache = RecordingPropertyCacheStore(property: property, organization: organization)
        let first = Session(propertyID: property.id, startedAt: Date(timeIntervalSince1970: 100), status: .completed)
        let second = Session(propertyID: property.id, startedAt: Date(timeIntervalSince1970: 200), status: .completed)
        let draft = Session(propertyID: property.id, startedAt: Date(timeIntervalSince1970: 50))
        let reader = CameraBaselineSessionReader(sessions: [second, draft, first])
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            sessionCatalogReader: reader, propertyCacheStore: cache,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.cameraPersistedBaselineSessionID(propertyID: property.id), first.id)
        XCTAssertGreaterThan(reader.reads, 0)
        XCTAssertEqual(Set(app.cameraLocalSessions(propertyID: property.id).map(\.id)), Set([first.id, second.id, draft.id]))
        cache.property.baselineSessionID = second.id
        let readsBeforeOverride = reader.reads
        XCTAssertEqual(app.cameraPersistedBaselineSessionID(propertyID: property.id), second.id)
        XCTAssertEqual(reader.reads, readsBeforeOverride)
    }

    func testDebugOrgRepairBridgeReadsAndWritesLocalCatalog() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DebugOrgRepairBridge-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DebugOrgRepairBridge-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStore(testStorageRootURL: root)
        let originalOrg = try store.createOrganization(Organization(name: "Original Org"))
        let property = try store.createProperty(Property(orgId: originalOrg.id, name: "Repair Candidate"))
        let app = AppState(localStore: store, userDefaults: defaults, disableCloudBackupForTests: true)
        defer { app.shutdown() }

        XCTAssertEqual(app.debugLocalOrgRepairProperties().map(\.id), [property.id])
        XCTAssertTrue(app.debugLocalOrgRepairOrganizations().contains { $0.id == originalOrg.id })

        let targetOrg = Organization(name: "Target Org")
        try app.debugCreateLocalOrgRepairOrganization(targetOrg)
        var updated = property
        updated.orgId = targetOrg.id
        try app.debugUpdateLocalOrgRepairProperty(updated)

        XCTAssertEqual(try store.fetchProperties().first?.orgId, targetOrg.id)
        XCTAssertTrue(app.debugLocalOrgRepairOrganizations().contains { $0.id == targetOrg.id })
    }

    func testLocalRefreshReadsInjectedCacheInsteadOfDefaultLocalStore() throws {
        let organization = Organization(name: "Cache Test")
        let property = Property(orgId: organization.id, name: "Injected Property")
        let cache = RecordingPropertyCacheStore(property: property, organization: organization)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-PropertyCache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-PropertyCache-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            propertyCacheStore: cache,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        app._debugRefreshPropertiesLocallyForTests()

        XCTAssertEqual(app._debugAllPropertiesForTests().map(\.id), [property.id])
        XCTAssertGreaterThan(cache.propertyReads, 0)
        XCTAssertGreaterThan(cache.organizationReads, 0)
        XCTAssertGreaterThan(cache.fingerprintReads, 0)
        XCTAssertTrue(try localStore.fetchProperties().isEmpty)
    }
}
