import XCTest
@testable import ScoutCapture

final class GuidedShotReclassificationPolicyTests: XCTestCase {
    func testMoveIntoOccupiedContextAssignsNextAngleAndKeepsPhoto() {
        let sessionID = UUID()
        let date = Date(timeIntervalSince1970: 100)
        let existing = GuidedShot(
            title: "B1 N Overview", building: "B1",
            targetElevation: "North", detailType: "Overview", angleIndex: 1
        )
        let photo = Shot()
        let moved = GuidedShot(
            title: "B1 S Sidewalk", building: "B1",
            targetElevation: "South", detailType: "Sidewalk", angleIndex: 1,
            shot: photo, isCompleted: true
        )

        let result = GuidedShotReclassificationPolicy.reclassify(
            [existing, moved], guidedShotID: moved.id,
            building: " B1 ", elevation: "North Elevation",
            detailType: " Overview ", sessionID: sessionID, now: date
        )

        XCTAssertEqual(result?.angleIndex, 2)
        XCTAssertEqual(result?.updatedShot.title, "B1 N Overview")
        XCTAssertEqual(result?.updatedShot.shot, photo)
        XCTAssertEqual(result?.updatedShot.isCompleted, true)
        XCTAssertEqual(result?.updatedShot.reassignedAt, date)
        XCTAssertEqual(result?.updatedShot.reassignedInSessionID, sessionID)
        XCTAssertEqual(result?.shots[0].angleIndex, 1)
    }

    func testReclassifyingSameContextCanRestoreAngleOne() {
        let photo = Shot()
        let guided = GuidedShot(
            title: "B1 N Overview", building: "B1",
            targetElevation: "North", detailType: "Overview", angleIndex: 2,
            shot: photo, isCompleted: true
        )
        let result = GuidedShotReclassificationPolicy.reclassify(
            [guided], guidedShotID: guided.id,
            building: "B1", elevation: "North", detailType: "Overview",
            sessionID: UUID()
        )
        XCTAssertEqual(result?.angleIndex, 1)
        XCTAssertEqual(result?.updatedShot.shot, photo)
    }

    func testIncompleteLocationDoesNotChangeShot() {
        let guided = GuidedShot(title: "B1 N Overview")
        XCTAssertNil(GuidedShotReclassificationPolicy.reclassify(
            [guided], guidedShotID: guided.id,
            building: "  ", elevation: "North", detailType: "Overview",
            sessionID: UUID()
        ))
    }
}
