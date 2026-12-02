import XCTest
@testable import ScoutCapture

private final class RecordingPropertyCacheStore: PropertyCacheStoring {
    let property: Property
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

@MainActor
final class PropertyCacheStoreTests: XCTestCase {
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
