import XCTest
@testable import ScoutCapture

final class FlaggedFollowUpResolutionPolicyTests: XCTestCase {
    func testResolutionLinksPhotoAndRecordsResolvedStatus() {
        let sessionID = UUID()
        let shot = Shot(
            capturedAt: Date(timeIntervalSince1970: 200),
            imageLocalIdentifier: "/captured.jpg"
        )
        let existing = Observation(propertyID: UUID(), status: .active)

        let updated = FlaggedFollowUpResolutionPolicy().updatedObservation(
            from: existing, shot: shot, sessionID: sessionID,
            photoReference: "/resolution.jpg", defaultPriority: "Medium",
            requiresReview: false, isRetake: false
        )

        XCTAssertEqual(updated.status, .resolved)
        XCTAssertEqual(updated.linkedShotID, shot.id)
        XCTAssertEqual(updated.shots.map(\.id), [shot.id])
        XCTAssertEqual(updated.resolutionPhotoRef, "/resolution.jpg")
        XCTAssertEqual(updated.priority, "Medium")
        XCTAssertEqual(updated.resolvedInSessionID, sessionID)
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .captured && $0.shotID == shot.id })
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .resolved && $0.field == Observation.fieldResolutionHistoryField })
    }

    func testReviewRetakeReplacesShotAndPreservesPriority() {
        let sessionID = UUID()
        let old = Shot(imageLocalIdentifier: "/old.jpg")
        let retake = Shot(id: old.id, imageLocalIdentifier: "/retake.jpg")
        let existing = Observation(
            propertyID: UUID(), status: .active,
            priority: "High", shots: [old]
        )

        let updated = FlaggedFollowUpResolutionPolicy().updatedObservation(
            from: existing, shot: retake, sessionID: sessionID,
            photoReference: nil, defaultPriority: "Medium",
            requiresReview: true, isRetake: true
        )

        XCTAssertEqual(updated.status, .pendingReview)
        XCTAssertEqual(updated.shots.count, 1)
        XCTAssertEqual(updated.shots.first?.imageLocalIdentifier, "/retake.jpg")
        XCTAssertEqual(updated.resolutionPhotoRef, "/retake.jpg")
        XCTAssertEqual(updated.priority, "High")
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .retake })
        XCTAssertTrue(updated.historyEvents.contains { $0.kind == .pendingReview })
    }
}
