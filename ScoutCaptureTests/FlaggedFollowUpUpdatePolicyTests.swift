import XCTest
@testable import ScoutCapture

final class FlaggedFollowUpUpdatePolicyTests: XCTestCase {
    func testFollowUpReopensResolvedIssueAndClearsResolutionState() {
        let sessionID = UUID()
        let shot = Shot(
            capturedAt: Date(timeIntervalSince1970: 200),
            imageLocalIdentifier: "/new.jpg", note: "New reason"
        )
        let existing = Observation(
            propertyID: UUID(), statement: "Old reason", status: .resolved,
            resolutionPhotoRef: "/resolution.jpg",
            resolutionStatement: "Previously resolved",
            resolvedInSessionID: UUID(),
            currentReason: "Old reason"
        )

        let updated = FlaggedFollowUpUpdatePolicy().updatedObservation(
            from: existing, shot: shot, sessionID: sessionID,
            building: "B1", elevation: "North", detailType: "Overview",
            defaultPriority: "Medium", defaultTrade: "Masonry",
            isRetake: false, reopenedAt: Date(timeIntervalSince1970: 210)
        )

        XCTAssertEqual(updated.status, .active)
        XCTAssertEqual(updated.linkedShotID, shot.id)
        XCTAssertEqual(updated.shots.map(\.id), [shot.id])
        XCTAssertEqual(updated.updatedInSessionID, sessionID)
        XCTAssertNil(updated.resolvedInSessionID)
        XCTAssertNil(updated.resolutionPhotoRef)
        XCTAssertNil(updated.resolutionStatement)
        XCTAssertEqual(updated.building, "B1")
        XCTAssertEqual(updated.targetElevation, "North")
        XCTAssertEqual(updated.detailType, "Overview")
        XCTAssertEqual(updated.priority, "Medium")
        XCTAssertEqual(updated.trade, "Masonry")
        XCTAssertEqual(updated.currentReason, "New reason")
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .captured && $0.shotID == shot.id })
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .reopened && $0.sessionID == sessionID })
        XCTAssertEqual(updated.updateHistory.last?.kind, .followUpCapture)
    }

    func testRetakeReplacesExistingShotAndPreservesIssueClassification() {
        let sessionID = UUID()
        let original = Shot(imageLocalIdentifier: "/old.jpg")
        let replacement = Shot(id: original.id, imageLocalIdentifier: "/new.jpg")
        let existing = Observation(
            propertyID: UUID(), status: .active,
            building: "B2", targetElevation: "South", detailType: "Sidewalk",
            priority: "High", trade: "Concrete", shots: [original]
        )

        let updated = FlaggedFollowUpUpdatePolicy().updatedObservation(
            from: existing, shot: replacement, sessionID: sessionID,
            building: "B1", elevation: "North", detailType: "Overview",
            defaultPriority: "Medium", defaultTrade: "Masonry", isRetake: true
        )

        XCTAssertEqual(updated.shots.count, 1)
        XCTAssertEqual(updated.shots.first?.imageLocalIdentifier, "/new.jpg")
        XCTAssertEqual(updated.building, "B2")
        XCTAssertEqual(updated.targetElevation, "South")
        XCTAssertEqual(updated.detailType, "Sidewalk")
        XCTAssertEqual(updated.priority, "High")
        XCTAssertEqual(updated.trade, "Concrete")
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .retake })
        XCTAssertFalse(updated.historyEvents.contains { $0.kind == .reopened })
    }
}
