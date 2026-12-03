import XCTest
@testable import ScoutCapture

final class GuidedCapturedRowUseCaseTests: XCTestCase {
    func testSavesCapturedRowAndSyncsSessionMetadata() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "Angle 1", building: "B1", targetElevation: "North",
                             detailType: "Overview", angleIndex: 1)
        let shot = Shot(imageLocalIdentifier: "photo")
        let store = CaptureRowStore(rows: [row], session: session)

        let result = try GuidedCapturedRowUseCase(store: store).apply(
            propertyID: propertyID, sessionID: session.id,
            guidedShotID: row.id, shot: shot, referenceImagePath: nil,
            expectedRetakeShotID: nil, capturedInCurrentSession: { _ in false }
        )

        XCTAssertEqual(result?.rows.first?.shot?.id, shot.id)
        XCTAssertEqual(store.rows.first?.shot?.id, shot.id)
        XCTAssertEqual(store.savedPropertyIDs, [propertyID])
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
    }

    func testRetakeMismatchDoesNotSave() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "Angle 1", shot: Shot(imageLocalIdentifier: "old"))
        let store = CaptureRowStore(rows: [row], session: session)

        let result = try GuidedCapturedRowUseCase(store: store).apply(
            propertyID: propertyID, sessionID: session.id,
            guidedShotID: row.id, shot: Shot(imageLocalIdentifier: "new"),
            referenceImagePath: nil, expectedRetakeShotID: UUID(),
            capturedInCurrentSession: { _ in true }
        )

        XCTAssertNil(result)
        XCTAssertTrue(store.savedPropertyIDs.isEmpty)
        XCTAssertTrue(store.syncedSessionIDs.isEmpty)
    }
}

private final class CaptureRowStore: GuidedSkipStore {
    var rows: [GuidedShot]
    let session: Session
    var savedPropertyIDs: [UUID] = []
    var syncedSessionIDs: [UUID] = []

    init(rows: [GuidedShot], session: Session) {
        self.rows = rows
        self.session = session
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] { rows }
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
