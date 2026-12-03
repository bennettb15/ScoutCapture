import XCTest
@testable import ScoutCapture

final class ResolutionRequiredCapturePolicyTests: XCTestCase {
    func testConfirmedPhotoResolvesIssueAndRecordsTransition() {
        let sessionID = UUID()
        let photo = Shot(
            capturedAt: Date(timeIntervalSince1970: 200),
            imageLocalIdentifier: "/photo.jpg"
        )
        let existing = Observation(
            propertyID: UUID(), status: .resolutionRequired
        )

        let updated = ResolutionRequiredCapturePolicy().updatedObservation(
            from: existing, shot: photo, sessionID: sessionID,
            photoReference: "/photo.jpg",
            resolvedAt: Date(timeIntervalSince1970: 210)
        )

        XCTAssertEqual(updated.status, .resolved)
        XCTAssertEqual(updated.linkedShotID, photo.id)
        XCTAssertEqual(updated.shots.map(\.id), [photo.id])
        XCTAssertEqual(updated.resolutionPhotoRef, "/photo.jpg")
        XCTAssertEqual(updated.updatedInSessionID, sessionID)
        XCTAssertEqual(updated.resolvedInSessionID, sessionID)
        XCTAssertEqual(updated.historyEvents.map(\.kind), [.captured, .resolved])
        XCTAssertEqual(updated.historyEvents.last?.beforeValue, "resolution_required")
    }

    func testRepeatedPhotoReplacesMatchingShot() {
        let prior = Shot(imageLocalIdentifier: "/old.jpg")
        let replacement = Shot(id: prior.id, imageLocalIdentifier: "/new.jpg")
        let existing = Observation(
            propertyID: UUID(), status: .resolutionRequired,
            linkedShotID: prior.id, shots: [prior]
        )

        let updated = ResolutionRequiredCapturePolicy().updatedObservation(
            from: existing, shot: replacement, sessionID: UUID(),
            photoReference: nil
        )

        XCTAssertEqual(updated.shots.count, 1)
        XCTAssertEqual(updated.shots.first?.imageLocalIdentifier, "/new.jpg")
        XCTAssertNil(updated.resolutionPhotoRef)
    }
}
