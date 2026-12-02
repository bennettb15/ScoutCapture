import XCTest
@testable import ScoutCapture

private final class RecordingGuidedShotRepository: GuidedShotRepository {
    var shots: [GuidedShot]
    private(set) var fetchCount = 0
    private(set) var fastFetchCount = 0
    private(set) var saveCount = 0
    var fastShots: [GuidedShot]?
    var predecessorShotIDResult: UUID?
    var retiredRowsResult = false
    private(set) var predecessorReads = 0
    private(set) var retiredReads = 0

    init(shots: [GuidedShot]) { self.shots = shots }

    func fetch(propertyID: UUID) throws -> [GuidedShot] {
        fetchCount += 1
        return shots
    }

    func save(_ shots: [GuidedShot], propertyID: UUID) throws {
        saveCount += 1
        self.shots = shots
    }

    func fetchForFastCapture(propertyID: UUID) throws -> [GuidedShot] {
        fastFetchCount += 1
        return fastShots ?? shots
    }

    func predecessorShotID(propertyID: UUID, guidedID: UUID) -> UUID? {
        predecessorReads += 1
        return predecessorShotIDResult
    }

    func hasRetiredRows(propertyID: UUID) -> Bool {
        retiredReads += 1
        return retiredRowsResult
    }
}

private struct StaticSideControlRowsReader: FastRuntimeSideControlRowsReading {
    let propertyID: UUID
    let guidedShot: GuidedShot

    func fetchCurrentRows(propertyID: UUID, includeGuided: Bool) -> FastRuntimeSideControlRows {
        guard propertyID == self.propertyID else { return .empty }
        return FastRuntimeSideControlRows(observations: [], guidedShots: includeGuided ? [guidedShot] : [])
    }
}

@MainActor
final class GuidedShotRepositoryIntegrationTests: XCTestCase {
    func testAsyncCameraRowsUseInjectedBackgroundReader() async throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SideControlRows-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SideControlRows-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let store = LocalStore(testStorageRootURL: root)
        let organization = try store.createOrganization(Organization(name: "Rows Org"))
        let property = try store.createProperty(Property(orgId: organization.id, name: "Rows Property"))
        let guidedShot = GuidedShot(title: "Injected camera row")
        let reader = StaticSideControlRowsReader(propertyID: property.id, guidedShot: guidedShot)
        let app = AppState(
            localStore: store, userDefaults: defaults, fastRuntimeSideControlRowsReader: reader,
            environment: [:], disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app.refreshProperties()
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: organization.id, name: organization.name, role: "owner")],
            activeOrganizationID: organization.id, ready: true
        )

        let payload = await app.fastRuntimePreviewSideControlPayloadFromCurrentRowsAsync(
            propertyID: property.id, sessionType: .fullDocumentation,
            currentSessionID: nil, priorPayload: .empty
        )

        XCTAssertEqual(payload.guidedShots.map(\.id), [guidedShot.id])
    }

    func testAppStateCountsAndSkipUseSameInjectedGuidedRepository() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-GuidedRepository-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-GuidedRepository-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Guided Repository Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Guided Repository Test")
        _ = try localStore.createProperty(property)
        let row = GuidedShot(title: "B1 North Overview")
        let repository = RecordingGuidedShotRepository(shots: [row])
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            guidedShotRepository: repository,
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

        XCTAssertEqual(app.propertyDataCounts(for: property.id).guided, 1)
        XCTAssertEqual(try app.cameraGuidedShots(propertyID: property.id).map(\.id), [row.id])
        let cameraSaveCount = repository.saveCount
        try app.cameraSaveGuidedShots([row], propertyID: property.id)
        XCTAssertEqual(repository.saveCount, cameraSaveCount + 1)
        let fastRow = GuidedShot(title: "Fast capture row")
        repository.fastShots = [fastRow]
        let fastPayload = app.fastRuntimePreviewSideControlPayloadFromCurrentRows(
            propertyID: property.id,
            sessionType: .fullDocumentation,
            currentSessionID: nil,
            priorPayload: .empty
        )
        XCTAssertEqual(fastPayload.guidedShots.map(\.id), [fastRow.id])
        XCTAssertEqual(repository.fastFetchCount, 1)
        let predecessorShotID = UUID()
        repository.predecessorShotIDResult = predecessorShotID
        repository.retiredRowsResult = true
        XCTAssertEqual(
            app.fastRuntimeGuidedPredecessorShotID(propertyID: property.id, guidedID: row.id),
            predecessorShotID
        )
        XCTAssertTrue(app.fastRuntimePropertyHasRetiredGuidedRows(propertyID: property.id))
        XCTAssertEqual(repository.predecessorReads, 1)
        XCTAssertEqual(repository.retiredReads, 1)
        let skipSaveCount = repository.saveCount
        XCTAssertTrue(app.fastRuntimeSetGuidedSkip(
            propertyID: property.id,
            sessionID: UUID(),
            guidedShotID: row.id,
            reason: .obstructed,
            otherNote: nil
        ))
        XCTAssertEqual(repository.shots.first?.skipReason, .obstructed)
        XCTAssertEqual(repository.saveCount, skipSaveCount + 1)
        XCTAssertGreaterThan(repository.fetchCount, 0)
        XCTAssertTrue(try localStore.fetchGuidedShots(propertyID: property.id).isEmpty)
    }
}
