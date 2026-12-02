import XCTest
@testable import ScoutCapture

private final class RecordingSessionCatalogWriter: SessionCatalogWriting {
    private(set) var sessions: [Session] = []
    private(set) var cascadeDeletedSessionIDs: [UUID] = []
    private(set) var directlyDeletedSessionIDs: [UUID] = []

    func deleteSession(id: UUID, propertyID: UUID) throws {
        directlyDeletedSessionIDs.append(id)
    }

    func deleteSessionCascade(id: UUID, propertyID: UUID) throws {
        cascadeDeletedSessionIDs.append(id)
    }

    func upsertSession(_ session: Session) throws -> Session {
        sessions.append(session)
        return session
    }
}

@MainActor
final class SessionCatalogWriterTests: XCTestCase {
    func testSessionTypePersistenceUsesInjectedLocalWriter() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-SessionWriter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-SessionWriter-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Session Writer Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Session Writer Test")
        _ = try localStore.createProperty(property)
        let writer = RecordingSessionCatalogWriter()
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            sessionCatalogWriter: writer,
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
        app.selectProperty(id: property.id)
        let started = try XCTUnwrap(app.startSession(skipPropertyStatusPreflight: true))

        let persisted = try XCTUnwrap(app.persistCurrentSessionType(.punchlistVisit))

        XCTAssertEqual(persisted.id, started.id)
        XCTAssertEqual(writer.sessions.map(\.id), [started.id])
        XCTAssertEqual(writer.sessions.first?.sessionType, .punchlistVisit)
        XCTAssertTrue(try localStore.fetchSessionsForCacheBuild(propertyID: property.id).isEmpty)
        XCTAssertTrue(app.deleteSession(propertyID: property.id, sessionID: started.id))
        XCTAssertEqual(writer.cascadeDeletedSessionIDs, [started.id])
        XCTAssertTrue(writer.directlyDeletedSessionIDs.isEmpty)
    }
}
