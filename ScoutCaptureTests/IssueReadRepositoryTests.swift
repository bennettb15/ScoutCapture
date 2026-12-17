import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeIssueReadRepository: IssueReadRepository {
    var byID: [RemoteObservationUpdateReplayRecord] = []
    var byNaturalKey: [RemoteObservationUpdateReplayRecord] = []
    private(set) var requestedIDs: [UUID] = []
    private(set) var requestedNaturalKey = false

    func remoteOnlyObservations(organizationID: UUID) async throws -> [RemoteOnlySessionDetailObservationRecord] { [] }
    func canonicalObservations(organizationID: UUID, sessionID: UUID) async throws -> [CanonicalReadRemoteObservationRecord] { [] }
    func observations(ids: [UUID], organizationID: UUID?) async throws -> [CanonicalReadRemoteObservationRecord] { [] }
    func canonicalObservationUpdates(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteObservationUpdateReplayRecord] { [] }
    func observationUpdates(ids: [UUID]) async throws -> [RemoteObservationUpdateReplayRecord] {
        requestedIDs = ids
        return byID
    }
    func naturalObservationUpdates(sessionIDs: [UUID], observationIDs: [UUID], updateTypes: [String]) async throws -> [RemoteObservationUpdateReplayRecord] {
        requestedNaturalKey = true
        return byNaturalKey
    }
    func overlayObservations(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistObservationRecord] { [] }
    func overlayUpdates(organizationID: UUID, propertyID: UUID) async throws -> [RemoteObservationUpdateReplayRecord] { [] }
    func overlayActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] { [] }
    func guidedNotes(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] { [] }
    func noteActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] { [] }
}

@MainActor
final class IssueReadRepositoryTests: XCTestCase {
    func testServerEditWinsAndOnlyUnsentLocalNotesSurvive() {
        let photo = UUID(), property = UUID()
        func note(_ id: UUID, _ text: String, pending: Bool) -> PortalPunchlistNote {
            PortalPunchlistNote(id: id.uuidString, sourceActivityID: id, issueID: photo,
                propertyID: property, activityType: "note_added", note: text, createdBy: nil,
                createdAt: nil, isAppNote: true, isPendingUpload: pending)
        }
        let id = UUID()
        let local = [photo: [note(id, "Before edit", pending: true), note(UUID(), "Unsent", pending: true),
                             note(UUID(), "Removed", pending: false)]]
        let remote = [photo: [note(id, "Portal edit", pending: false)]]
        let merged = AppState.mergeIssueNotes(local: local, remote: remote)
        XCTAssertEqual(merged[photo]?.map(\.note).sorted(), ["Portal edit", "Unsent"])
        XCTAssertEqual(merged[photo]?.filter(\.isPendingUpload).count, 1)
    }

    func testInjectedReaderMergesIDAndNaturalKeyPreflightWithoutSupabase() async throws {
        let orgID = UUID(), propertyID = UUID(), sessionID = UUID(), observationID = UUID()
        let expectedID = UUID(), naturalID = UUID()
        let reader = FakeIssueReadRepository()
        reader.byID = [try record(id: expectedID, orgID: orgID, propertyID: propertyID,
                                  sessionID: sessionID, observationID: observationID)]
        reader.byNaturalKey = [reader.byID[0], try record(id: naturalID, orgID: orgID,
                                  propertyID: propertyID, sessionID: sessionID, observationID: observationID)]
        let suite = "IssueReadRepositoryTests-\(UUID().uuidString)"
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite)),
            userDefaults: try XCTUnwrap(UserDefaults(suiteName: suite)),
            environment: [:], issueReadRepository: reader, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Test", role: "owner")],
            activeOrganizationID: orgID, ready: true
        )
        let natural = ObservationUpdateReplayRow(
            id: expectedID, orgID: orgID, propertyID: propertyID,
            observationID: observationID, sessionID: sessionID, shotID: nil,
            updateType: "created", status: "active", message: nil,
            note: nil, priority: nil, trade: nil, capturedAt: nil,
            createdAt: Date(), updatedAt: Date(), updatedBy: nil
        )
        let fetched = await app._debugFetchIssueUpdatePreflightRowsForTests(
            updateIDs: [expectedID], naturalRows: [natural]
        )
        let rows = try XCTUnwrap(fetched)
        XCTAssertEqual(Set(rows.map(\.id)), Set([expectedID, naturalID]))
        XCTAssertEqual(reader.requestedIDs, [expectedID])
        XCTAssertTrue(reader.requestedNaturalKey)
        XCTAssertTrue(rows.allSatisfy { $0.orgID == orgID && $0.propertyID == propertyID })
    }

    private func record(id: UUID, orgID: UUID, propertyID: UUID, sessionID: UUID,
                        observationID: UUID) throws -> RemoteObservationUpdateReplayRecord {
        let fields = [
            "id": id.uuidString, "org_id": orgID.uuidString,
            "property_id": propertyID.uuidString, "session_id": sessionID.uuidString,
            "observation_id": observationID.uuidString,
            "update_type": "created", "status": "active"
        ]
        let data = try JSONSerialization.data(withJSONObject: fields)
        return try JSONDecoder().decode(RemoteObservationUpdateReplayRecord.self, from: data)
    }
}
