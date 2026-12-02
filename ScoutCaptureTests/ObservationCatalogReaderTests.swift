import XCTest
@testable import ScoutCapture

private final class RecordingObservationCatalogReader: ObservationCatalogReading {
    let observation: Observation
    private(set) var reads: [UUID] = []

    init(observation: Observation) { self.observation = observation }

    func fetchObservations(propertyID: UUID) throws -> [Observation] {
        reads.append(propertyID)
        return propertyID == observation.propertyID ? [observation] : []
    }
}

@MainActor
final class ObservationCatalogReaderTests: XCTestCase {
    func testPropertyCountsUseInjectedObservationReader() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-ObservationReader-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-ObservationReader-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Observation Reader Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Observation Reader Test")
        _ = try localStore.createProperty(property)
        let observation = Observation(propertyID: property.id, statement: "Test issue")
        let reader = RecordingObservationCatalogReader(observation: observation)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            observationCatalogReader: reader,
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

        let counts = app.propertyDataCounts(for: property.id)

        XCTAssertEqual(counts.observations, 1)
        XCTAssertEqual(app.localObservations(propertyID: property.id).map(\.id), [observation.id])
        XCTAssertEqual(try app.cameraObservations(propertyID: property.id).map(\.id), [observation.id])
        XCTAssertTrue(reader.reads.contains(property.id))
        XCTAssertTrue(try localStore.fetchObservations(propertyID: property.id).isEmpty)
    }
}
