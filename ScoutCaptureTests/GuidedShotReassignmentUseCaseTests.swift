import XCTest
@testable import ScoutCapture

final class GuidedShotReassignmentUseCaseTests: XCTestCase {
    func testPreparedReassignmentMovesPhotoOnlyWhenSaved() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let photo = Shot(imageLocalIdentifier: "photo")
        let source = GuidedShot(title: "Source", building: "B1", targetElevation: "North",
                                detailType: "Overview", angleIndex: 1,
                                shot: photo, isCompleted: true)
        let target = GuidedShot(title: "Target", building: "B1", targetElevation: "North",
                                detailType: "Overview", angleIndex: 2)
        let store = ReassignmentStore(rows: [source, target], session: session)
        let useCase = GuidedShotReassignmentUseCase(store: store)

        let plan = try useCase.prepare(
            propertyID: propertyID, sessionID: session.id,
            sourceID: source.id, targetID: target.id
        )

        XCTAssertNotNil(plan)
        XCTAssertEqual(store.rows.first?.shot?.id, photo.id)
        XCTAssertEqual(store.saveCount, 0)
        try useCase.save(plan!, propertyID: propertyID, sessionID: session.id)
        XCTAssertNil(store.rows.first?.shot)
        XCTAssertEqual(store.rows.last?.shot?.id, photo.id)
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
    }

    func testInvalidTargetProducesNoPlanOrWrite() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let source = GuidedShot(title: "Source")
        let store = ReassignmentStore(rows: [source], session: session)
        XCTAssertNil(try GuidedShotReassignmentUseCase(store: store).prepare(
            propertyID: propertyID, sessionID: session.id,
            sourceID: source.id, targetID: UUID()
        ))
        XCTAssertEqual(store.saveCount, 0)
    }
}

private final class ReassignmentStore: GuidedSkipStore {
    var rows: [GuidedShot]
    let session: Session
    var saveCount = 0
    var syncedSessionIDs: [UUID] = []

    init(rows: [GuidedShot], session: Session) {
        self.rows = rows
        self.session = session
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] { rows }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { [session] }

    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        rows = shots
        saveCount += 1
    }

    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws {
        syncedSessionIDs.append(sessionID)
    }
}
