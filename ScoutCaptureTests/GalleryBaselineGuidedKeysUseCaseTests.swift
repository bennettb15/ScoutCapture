import XCTest
@testable import ScoutCapture

final class GalleryBaselineGuidedKeysUseCaseTests: XCTestCase {
    func testIncludesReferencedAndBaselineCapturedRowsOnly() {
        let propertyID = UUID()
        let baseline = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100),
                               endedAt: Date(timeIntervalSince1970: 200))
        let reader = BaselineGuidedReader(sessions: [baseline], rows: [
            GuidedShot(title: "Reference", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 1, referenceImagePath: "photo.jpg"),
            GuidedShot(title: "Captured", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 2,
                       shot: Shot(capturedAt: Date(timeIntervalSince1970: 150))),
            GuidedShot(title: "Later", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 3,
                       shot: Shot(capturedAt: Date(timeIntervalSince1970: 250))),
            GuidedShot(title: "Uncaptured", building: "B1", targetElevation: "North",
                       detailType: "Overview", angleIndex: 4)
        ])

        let keys = GalleryBaselineGuidedKeysUseCase(reader: reader).keys(
            propertyID: propertyID, baselineSessionID: baseline.id
        )

        XCTAssertEqual(keys, ["b1|north|overview|1", "b1|north|overview|2"])
        XCTAssertEqual(reader.sessionPropertyIDs, [propertyID])
        XCTAssertEqual(reader.rowPropertyIDs, [propertyID])
    }

    func testMissingBaselineSkipsReads() {
        let reader = BaselineGuidedReader(sessions: [], rows: [])
        XCTAssertTrue(GalleryBaselineGuidedKeysUseCase(reader: reader).keys(
            propertyID: UUID(), baselineSessionID: nil
        ).isEmpty)
        XCTAssertTrue(reader.sessionPropertyIDs.isEmpty)
        XCTAssertTrue(reader.rowPropertyIDs.isEmpty)
    }
}

private final class BaselineGuidedReader: GalleryBaselineGuidedReading {
    let sessions: [Session]
    let rows: [GuidedShot]
    var sessionPropertyIDs: [UUID] = []
    var rowPropertyIDs: [UUID] = []

    init(sessions: [Session], rows: [GuidedShot]) {
        self.sessions = sessions
        self.rows = rows
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] {
        sessionPropertyIDs.append(propertyID)
        return sessions
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        rowPropertyIDs.append(propertyID)
        return rows
    }
}
