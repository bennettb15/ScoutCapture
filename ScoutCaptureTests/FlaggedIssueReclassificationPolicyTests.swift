import XCTest
@testable import ScoutCapture

final class FlaggedIssueReclassificationPolicyTests: XCTestCase {
    func testReclassifiesIssueAndRecordsLocationHistoryWithoutLosingPhoto() {
        let sessionID = UUID()
        let photo = Shot()
        let now = Date(timeIntervalSince1970: 200)
        let issue = Observation(
            propertyID: UUID(),
            statement: "Masonry crack",
            linkedShotID: photo.id,
            building: "B1",
            targetElevation: "North",
            detailType: "Overview",
            targetAngleIndex: 1,
            priority: "medium",
            trade: "Masonry",
            shots: [photo]
        )

        let result = FlaggedIssueReclassificationPolicy.reclassify(
            issue,
            building: " B1 ",
            elevation: "South Elevation",
            detailType: " Sidewalk ",
            angleIndex: 2,
            sessionID: sessionID,
            now: now
        )

        XCTAssertEqual(result?.shotID, photo.id)
        XCTAssertEqual(result?.observation.building, "B1")
        XCTAssertEqual(result?.observation.targetElevation, "South")
        XCTAssertEqual(result?.observation.detailType, "Sidewalk")
        XCTAssertEqual(result?.observation.targetAngleIndex, 2)
        XCTAssertEqual(result?.observation.shots, [photo])
        XCTAssertEqual(result?.observation.trade, "Masonry")
        XCTAssertEqual(result?.observation.updatedInSessionID, sessionID)
        XCTAssertEqual(result?.observation.updatedAt, now)
        XCTAssertEqual(result?.observation.historyEvents.last?.kind, .reclassified)
        XCTAssertEqual(result?.observation.historyEvents.last?.beforeValue, "B1 N Overview")
        XCTAssertEqual(result?.observation.historyEvents.last?.afterValue, "B1 S Sidewalk")
        XCTAssertEqual(result?.observation.historyEvents.last?.field, "location")
        XCTAssertEqual(result?.observation.historyEvents.last?.shotID, photo.id)
    }

    func testRejectsIncompleteLocation() {
        let issue = Observation(propertyID: UUID(), statement: "Issue")
        XCTAssertNil(FlaggedIssueReclassificationPolicy.reclassify(
            issue, building: " ", elevation: "North", detailType: "Overview",
            angleIndex: 1, sessionID: UUID()
        ))
    }
}
