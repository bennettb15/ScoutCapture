import XCTest
@testable import ScoutCapture

private final class InMemoryGuidedChecklistStore: GuidedChecklistPersisting {
    var sessions: [Session] = []
    var saved: [GuidedShot] = []
    var synced: [GuidedShot] = []
    var syncSessionID: UUID?
    var failSave = false

    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        if failSave { throw NSError(domain: "GuidedChecklistStore", code: 1) }
        saved = shots
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] {
        sessions.filter { $0.propertyID == propertyID }
    }

    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws {
        syncSessionID = sessionID
        synced = guidedShots
    }
}

final class GuidedChecklistPersistenceUseCaseTests: XCTestCase {
    private func rows() -> [GuidedShot] {
        [
            GuidedShot(title: "B1 N Overview", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 1),
            GuidedShot(title: "B1 N Overview", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 1)
        ]
    }

    func testSaveNormalizesAnglesAndSyncsExistingSession() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let store = InMemoryGuidedChecklistStore()
        store.sessions = [session]

        let result = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows(), propertyID: propertyID, activeSessionID: session.id
        )

        XCTAssertEqual(Set(result.compactMap(\.angleIndex)), [1, 2])
        XCTAssertEqual(store.saved, result)
        XCTAssertEqual(store.synced, result)
        XCTAssertEqual(store.syncSessionID, session.id)
    }

    func testUnpersistedSessionDoesNotReceiveMetadataSync() throws {
        let store = InMemoryGuidedChecklistStore()
        let result = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows(), propertyID: UUID(), activeSessionID: UUID()
        )
        XCTAssertEqual(store.saved, result)
        XCTAssertNil(store.syncSessionID)
    }

    func testFailedSaveDoesNotSyncSession() {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let store = InMemoryGuidedChecklistStore()
        store.sessions = [session]
        store.failSave = true
        XCTAssertThrowsError(try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows(), propertyID: propertyID, activeSessionID: session.id
        ))
        XCTAssertNil(store.syncSessionID)
    }
}
