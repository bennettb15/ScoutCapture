import XCTest
@testable import ScoutCapture

private final class RecordingSessionCatalogReader: SessionCatalogReading {
    let session: Session
    private(set) var cacheReads: [UUID] = []
    private(set) var visibleReads: [UUID] = []

    init(session: Session) { self.session = session }

    func fetchSessions(propertyID: UUID) throws -> [Session] {
        visibleReads.append(propertyID)
        return []
    }

    func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session] {
        cacheReads.append(propertyID)
        return propertyID == session.propertyID ? [session] : []
    }
}

@MainActor
final class SessionCatalogReaderTests: XCTestCase {
    func testRecentlyDeletedListUsesInjectedSessionCatalog() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-SessionCatalog-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-SessionCatalog-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Session Catalog Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Session Catalog Test")
        _ = try localStore.createProperty(property)
        let session = Session(propertyID: property.id, deletedAt: Date())
        let reader = RecordingSessionCatalogReader(session: session)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            sessionCatalogReader: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        app.refreshProperties()
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organization.id, name: organization.name, role: "owner"
            )],
            activeOrganizationID: organization.id,
            ready: true
        )

        XCTAssertEqual(app.recentlyDeletedSessions().map(\.id), [session.id])
        XCTAssertTrue(reader.cacheReads.contains(property.id))
        XCTAssertTrue(try localStore.fetchSessionsForCacheBuild(propertyID: property.id).isEmpty)
    }
}
