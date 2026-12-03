import XCTest
@testable import ScoutCapture

final class GuidedShotLabelEditUseCaseTests: XCTestCase {
    func testUpdatesLabelAndSyncsPersistedSession() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "B1 N Overview", building: "B1",
                             targetElevation: "North", detailType: "Overview", angleIndex: 1)
        let store = LabelEditStore(rows: [row], sessions: [session])

        XCTAssertTrue(try GuidedShotLabelEditUseCase(store: store).update(
            propertyID: propertyID, sessionID: session.id,
            guidedShotID: row.id, detailLabel: "  Sidewalk  "
        ))

        XCTAssertEqual(store.rows.first?.detailType, "Sidewalk")
        XCTAssertEqual(store.rows.first?.labelEditedInSessionID, session.id)
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
    }

    func testBlankLabelDoesNotSave() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "Original")
        let store = LabelEditStore(rows: [row], sessions: [session])

        XCTAssertFalse(try GuidedShotLabelEditUseCase(store: store).update(
            propertyID: propertyID, sessionID: session.id,
            guidedShotID: row.id, detailLabel: "  "
        ))
        XCTAssertEqual(store.saveCount, 0)
    }
}

private final class LabelEditStore: GuidedSkipStore {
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
