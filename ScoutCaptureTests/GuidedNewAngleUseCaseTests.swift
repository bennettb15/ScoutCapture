import XCTest
@testable import ScoutCapture

final class GuidedNewAngleUseCaseTests: XCTestCase {
    func testCreatesNextAngleAndSavesSessionChecklist() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let prior = GuidedShot(title: "B1 N Overview", building: "B1",
                               targetElevation: "North", detailType: "Overview", angleIndex: 1)
        let store = NewAngleStore(rows: [prior], session: session)
        let photo = Shot(imageLocalIdentifier: "photo")

        let result = try GuidedNewAngleUseCase(store: store).create(
            propertyID: propertyID, sessionID: session.id, shot: photo,
            building: " B1 ", elevation: " North ", detailType: " Overview ",
            preferredAngleIndex: nil
        )

        XCTAssertEqual(result?.created.angleIndex, 2)
        XCTAssertEqual(result?.created.title, "B1 N Overview")
        XCTAssertEqual(result?.created.shot?.id, photo.id)
        XCTAssertEqual(store.rows.count, 2)
        XCTAssertEqual(store.savedPropertyIDs, [propertyID])
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
    }

    func testInvalidLocationSkipsReadAndSave() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let store = NewAngleStore(rows: [], session: session)
        XCTAssertNil(try GuidedNewAngleUseCase(store: store).create(
            propertyID: propertyID, sessionID: session.id, shot: Shot(),
            building: " ", elevation: "North", detailType: "Overview",
            preferredAngleIndex: nil
        ))
        XCTAssertEqual(store.readCount, 0)
        XCTAssertTrue(store.savedPropertyIDs.isEmpty)
    }
}

private final class NewAngleStore: GuidedSkipStore {
    var rows: [GuidedShot]
    let session: Session
    var readCount = 0
    var savedPropertyIDs: [UUID] = []
    var syncedSessionIDs: [UUID] = []

    init(rows: [GuidedShot], session: Session) {
        self.rows = rows
        self.session = session
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        readCount += 1
        return rows
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] { [session] }

    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        rows = shots
        savedPropertyIDs.append(propertyID)
    }

    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws {
        syncedSessionIDs.append(sessionID)
    }
}
