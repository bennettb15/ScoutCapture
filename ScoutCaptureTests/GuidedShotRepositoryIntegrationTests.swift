import XCTest
@testable import ScoutCapture

private final class RecordingGuidedShotRepository: GuidedShotRepository {
    var shots: [GuidedShot]
    private(set) var fetchCount = 0
    private(set) var saveCount = 0

    init(shots: [GuidedShot]) { self.shots = shots }

    func fetch(propertyID: UUID) throws -> [GuidedShot] {
        fetchCount += 1
        return shots
    }

    func save(_ shots: [GuidedShot], propertyID: UUID) throws {
        saveCount += 1
        self.shots = shots
    }
}

@MainActor
final class GuidedShotRepositoryIntegrationTests: XCTestCase {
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
        XCTAssertTrue(app.fastRuntimeSetGuidedSkip(
            propertyID: property.id,
            sessionID: UUID(),
            guidedShotID: row.id,
            reason: .obstructed,
            otherNote: nil
        ))
        XCTAssertEqual(repository.shots.first?.skipReason, .obstructed)
        XCTAssertEqual(repository.saveCount, 1)
        XCTAssertGreaterThan(repository.fetchCount, 0)
        XCTAssertTrue(try localStore.fetchGuidedShots(propertyID: property.id).isEmpty)
    }
}
