import XCTest
@testable import ScoutCapture

final class CapturedFlaggedIssueFactoryTests: XCTestCase {
    func testCreatesIssueLinkedToPhotoWithCaptureHistory() {
        let propertyID = UUID()
        let sessionID = UUID()
        let capturedAt = Date(timeIntervalSince1970: 100)
        let photo = Shot(capturedAt: capturedAt)

        let issue = CapturedFlaggedIssueFactory.make(
            propertyID: propertyID,
            sessionID: sessionID,
            shot: photo,
            noteText: "  Cracked masonry  ",
            normalizedPriority: "Medium",
            canonicalTrade: "Masonry",
            building: "B1",
            elevation: "North",
            detailType: "Overview"
        )

        XCTAssertEqual(issue?.propertyID, propertyID)
        XCTAssertEqual(issue?.sessionID, sessionID)
        XCTAssertEqual(issue?.linkedShotID, photo.id)
        XCTAssertEqual(issue?.shots, [photo])
        XCTAssertEqual(issue?.statement, "Cracked masonry")
        XCTAssertEqual(issue?.currentReason, "Cracked masonry")
        XCTAssertEqual(issue?.priority, "Medium")
        XCTAssertEqual(issue?.trade, "Masonry")
        XCTAssertEqual(issue?.historyEvents.map(\.kind), [.created, .captured])
        XCTAssertEqual(issue?.historyEvents.map(\.timestamp), [capturedAt, capturedAt])
        XCTAssertEqual(issue?.historyEvents.map(\.shotID), [photo.id, photo.id])
    }

    func testUsesRequestedCaptureKindAndRejectsMissingInputs() {
        let photo = Shot()
        let result = CapturedFlaggedIssueFactory.make(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "Follow-up", normalizedPriority: "High", canonicalTrade: "Roofing",
            building: "B1", elevation: "South", detailType: "Roof",
            historyCaptureKind: .retake
        )
        XCTAssertEqual(result?.historyEvents.last?.kind, .retake)
        XCTAssertNil(CapturedFlaggedIssueFactory.make(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "", normalizedPriority: "High", canonicalTrade: "Roofing",
            building: "B1", elevation: "South", detailType: "Roof"
        ))
        XCTAssertNil(CapturedFlaggedIssueFactory.make(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "Issue", normalizedPriority: "", canonicalTrade: "Roofing",
            building: "B1", elevation: "South", detailType: "Roof"
        ))
    }
}
