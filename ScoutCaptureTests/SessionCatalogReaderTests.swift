import XCTest
@testable import ScoutCapture

private final class RecordingSessionCatalogReader: SessionCatalogReading {
    let session: Session
    private(set) var cacheReads: [UUID] = []
    private(set) var indexReads: [UUID] = []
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

    func fetchSessionsIndexOnly(propertyID: UUID) throws -> [Session] {
        indexReads.append(propertyID)
        return propertyID == session.propertyID ? [session] : []
    }
}

private struct StartupDraftIndexStore: FastRuntimeDraftIndexStoring {
    let entry: FastRuntimeSavedDraftSummary

    func load() -> [UUID: FastRuntimeSavedDraftSummary] { [entry.propertyID: entry] }
    func save(_ summaries: [FastRuntimeSavedDraftSummary]) throws {}
    func delete() -> Bool { false }
}

@MainActor
final class SessionCatalogReaderTests: XCTestCase {
    func testStartupDraftBadgeReadsSessionIndexWithoutRecovery() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-DraftBadge-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-DraftBadge-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let reader = RecordingSessionCatalogReader(session: session)
        let entry = FastRuntimeSavedDraftSummary(
            propertyID: propertyID, sessionID: session.id, orgID: nil,
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: nil, ownerEmail: nil, ownerDeviceID: nil,
            createdAt: Date(), updatedAt: Date(), photoCount: 1,
            lastLocationMode: "exterior", lastMetadataContext: nil,
            draftRootPath: "/test/draft", metadataPath: "/test/draft/Metadata/fast-lane-shots.json"
        )
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            sessionCatalogReader: reader,
            fastRuntimeDraftIndexStore: StartupDraftIndexStore(entry: entry),
            environment: [:], disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertTrue(reader.indexReads.contains(propertyID))
        XCTAssertFalse(reader.cacheReads.contains(propertyID))
    }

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
