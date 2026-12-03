import XCTest
@testable import ScoutCapture

private final class SingleObservationReader: ObservationCatalogReading {
    let observation: Observation
    init(_ observation: Observation) { self.observation = observation }
    func fetchObservations(propertyID: UUID) throws -> [Observation] {
        propertyID == observation.propertyID ? [observation] : []
    }
}

private final class RecordingObservationWriter: ObservationCatalogWriting {
    private(set) var created: [Observation] = []
    private(set) var updated: [Observation] = []
    private(set) var deletedIDs: [UUID] = []

    func createObservation(_ observation: Observation) throws -> Observation {
        created.append(observation)
        return observation
    }

    func updateObservation(_ observation: Observation) throws -> Observation {
        updated.append(observation)
        return observation
    }

    func deleteObservation(id: UUID, propertyID: UUID) throws {
        deletedIDs.append(id)
    }
}

@MainActor
final class ObservationCatalogWriterTests: XCTestCase {
    func testCameraObservationWritesUseInjectedWriter() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-CameraObservationWriter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Camera Writer Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Camera Writer Test")
        _ = try localStore.createProperty(property)
        let writer = RecordingObservationWriter()
        let app = AppState(
            localStore: localStore,
            observationCatalogWriter: writer,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let observation = Observation(propertyID: property.id, statement: "Camera issue")

        let created = try app.cameraCreateObservation(observation)
        var revised = created
        revised.statement = "Updated camera issue"
        let updated = try app.cameraUpdateObservation(revised)
        _ = try app.galleryUpdateObservation(revised)
        try app.galleryDeleteObservation(id: observation.id, propertyID: property.id)

        XCTAssertEqual(writer.created.map(\.id), [observation.id])
        XCTAssertEqual(writer.updated.map(\.id), [observation.id, observation.id])
        XCTAssertEqual(writer.deletedIDs, [observation.id])
        XCTAssertEqual(updated.statement, "Updated camera issue")
        XCTAssertTrue(try localStore.fetchObservations(propertyID: observation.propertyID).isEmpty)
    }

    func testFlagDetailsUseInjectedLocalWriter() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-ObservationWriter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-ObservationWriter-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Observation Writer Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Observation Writer Test")
        _ = try localStore.createProperty(property)
        let original = Observation(propertyID: property.id, statement: "Original reason")
        let writer = RecordingObservationWriter()
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            observationCatalogReader: SingleObservationReader(original),
            observationCatalogWriter: writer,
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

        let didUpdate = app.updateFlagDetails(
            propertyID: property.id,
            observationID: original.id,
            sessionID: UUID(),
            reason: "Updated reason",
            priority: "Medium",
            trade: "Masonry"
        )

        XCTAssertTrue(didUpdate)
        XCTAssertEqual(writer.updated.map(\.id), [original.id])
        XCTAssertEqual(writer.updated.first?.currentReason, "Updated reason")
        XCTAssertEqual(writer.updated.first?.priority, "Medium")
        XCTAssertEqual(writer.updated.first?.trade, "Masonry")
        XCTAssertTrue(try localStore.fetchObservations(propertyID: property.id).isEmpty)
    }
}
