import XCTest
@testable import ScoutCapture

final class GuidedSkipUseCaseTests: XCTestCase {
    func testMarkAndUndoSkipPersistSameRowAndSessionMetadata() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "Angle 1", building: "B1", targetElevation: "North",
                             detailType: "Overview", angleIndex: 1,
                             shot: Shot(imageLocalIdentifier: "photo"), isCompleted: true)
        let store = SkipStore(rows: [row], sessions: [session])
        let useCase = GuidedSkipUseCase(store: store)

        XCTAssertTrue(try useCase.markSkipped(
            guidedShotID: row.id, propertyID: propertyID, sessionID: session.id,
            reason: .other, otherNote: "  blocked  "
        ))
        XCTAssertEqual(store.rows.first?.skipReason, .other)
        XCTAssertEqual(store.rows.first?.skipReasonNote, "blocked")
        XCTAssertEqual(store.rows.first?.skipSessionID, session.id)
        XCTAssertNil(store.rows.first?.shot)
        XCTAssertEqual(store.rows.first?.isCompleted, false)
        XCTAssertEqual(store.syncedSessionIDs, [session.id])

        XCTAssertTrue(try useCase.undoSkip(
            guidedShotID: row.id, propertyID: propertyID, sessionID: session.id
        ))
        XCTAssertNil(store.rows.first?.skipReason)
        XCTAssertNil(store.rows.first?.skipReasonNote)
        XCTAssertNil(store.rows.first?.skipSessionID)
        XCTAssertEqual(store.syncedSessionIDs, [session.id, session.id])
    }

    func testMissingRowDoesNotSave() throws {
        let store = SkipStore(rows: [], sessions: [])
        XCTAssertFalse(try GuidedSkipUseCase(store: store).undoSkip(
            guidedShotID: UUID(), propertyID: UUID(), sessionID: nil
        ))
        XCTAssertEqual(store.saveCount, 0)
    }
}

private final class SkipStore: GuidedSkipStore {
    var rows: [GuidedShot]
    let sessions: [Session]
    var saveCount = 0
    var syncedSessionIDs: [UUID] = []

    init(rows: [GuidedShot], sessions: [Session]) {
        self.rows = rows
        self.sessions = sessions
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] { rows }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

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
