import XCTest
@testable import ScoutCapture

final class GuidedShotReclassificationUseCaseTests: XCTestCase {
    func testReclassifiesCapturedRowAndItsShotMetadata() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let photo = Shot(imageLocalIdentifier: "photo")
        let row = GuidedShot(title: "B1 N Overview", building: "B1",
                             targetElevation: "North", detailType: "Overview",
                             angleIndex: 1, shot: photo, isCompleted: true)
        let shotMetadata = ShotMetadata(
            shotID: photo.id, propertyID: propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shotMetadata], issues: []
        )
        let store = ReclassificationStore(rows: [row], session: session, metadata: metadata)

        XCTAssertTrue(try GuidedShotReclassificationUseCase(store: store).reclassify(
            propertyID: propertyID, sessionID: session.id, guidedShotID: row.id,
            building: "B1", elevation: "South", detailType: "Sidewalk"
        ))

        XCTAssertEqual(store.rows.first?.detailType, "Sidewalk")
        XCTAssertEqual(store.rows.first?.shot?.id, photo.id)
        XCTAssertEqual(store.metadata.shots.first?.detailType, "Sidewalk")
        XCTAssertEqual(store.metadata.shots.first?.elevation, "South")
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
        XCTAssertEqual(store.scheduledShotIDs, [photo.id])
    }

    func testMissingRowDoesNotWrite() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
        let store = ReclassificationStore(rows: [], session: session, metadata: metadata)
        XCTAssertFalse(try GuidedShotReclassificationUseCase(store: store).reclassify(
            propertyID: propertyID, sessionID: session.id, guidedShotID: UUID(),
            building: "B1", elevation: "South", detailType: "Sidewalk"
        ))
        XCTAssertEqual(store.saveCount, 0)
        XCTAssertTrue(store.scheduledShotIDs.isEmpty)
    }
}

private final class ReclassificationStore: GuidedShotReclassificationStore {
    var rows: [GuidedShot]
    let session: Session
    var metadata: SessionMetadata
    var saveCount = 0
    var syncedSessionIDs: [UUID] = []
    var scheduledShotIDs: [UUID] = []

    init(rows: [GuidedShot], session: Session, metadata: SessionMetadata) {
        self.rows = rows
        self.session = session
        self.metadata = metadata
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

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        metadata
    }

    func cameraSaveSessionMetadata(
        propertyID: UUID, sessionID: UUID, metadata: SessionMetadata
    ) throws {
        self.metadata = metadata
    }

    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduledShotIDs.append(shotID)
    }
}
