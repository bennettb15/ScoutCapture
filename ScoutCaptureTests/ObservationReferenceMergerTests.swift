import XCTest
@testable import ScoutCapture

private final class RecordingObservationReferenceMerger: ObservationReferenceMerging {
    private(set) var shotReferences: [FlaggedShotReference] = []

    func mergeRemoteFlaggedReferenceObservations(
        propertyID: UUID, sessionID: UUID, metadata: SessionMetadata
    ) throws {}

    func mergeRemoteFlaggedShotReferences(
        propertyID: UUID, references: [FlaggedShotReference]
    ) throws -> Int {
        shotReferences = references
        return references.count
    }
}

@MainActor
final class ObservationReferenceMergerTests: XCTestCase {
    func testRemoteShotReferenceUsesInjectedMerger() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-ObservationMerge-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-ObservationMerge-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Observation Merge Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Observation Merge Test")
        _ = try localStore.createProperty(property)
        let shotID = UUID(), sessionID = UUID(), issueID = UUID()
        let json = """
        [{
          "id": "\(shotID.uuidString)",
          "org_id": "\(organization.id.uuidString)",
          "property_id": "\(property.id.uuidString)",
          "session_id": "\(sessionID.uuidString)",
          "created_at": "2026-09-25T12:00:00Z",
          "building": "B1",
          "elevation": "North",
          "detail_type": "Overview",
          "angle_index": 1,
          "is_guided": true,
          "is_flagged": true,
          "issue_id": "\(issueID.uuidString)",
          "issue_status": "active",
          "storage_bucket": "media",
          "storage_path": "orgs/test/flagged.jpg"
        }]
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(json.utf8))
        let merger = RecordingObservationReferenceMerger()
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            observationReferenceMerger: merger,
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

        let count = app.mergeRemoteFlaggedShotReferences(
            rows,
            propertyID: property.id,
            activeOrganizationID: organization.id
        )

        XCTAssertEqual(count, 1)
        XCTAssertEqual(merger.shotReferences.map(\.shot.id), [shotID])
        XCTAssertEqual(merger.shotReferences.first?.issueID, issueID)
        XCTAssertTrue(try localStore.fetchObservations(propertyID: property.id).isEmpty)
    }
}
