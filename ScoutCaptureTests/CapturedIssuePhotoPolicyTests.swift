import XCTest
@testable import ScoutCapture

final class CapturedIssuePhotoPolicyTests: XCTestCase {
    func testReturnsLinkedPhotoOnlyWhenIssueUpdatedInCurrentSession() {
        let propertyID = UUID()
        let sessionID = UUID()
        let old = Shot(imageLocalIdentifier: "/old.jpg")
        let linked = Shot(imageLocalIdentifier: " /captured.jpg ")
        let observation = Observation(
            propertyID: propertyID,
            linkedShotID: linked.id,
            updatedInSessionID: sessionID,
            shots: [old, linked]
        )
        let policy = CapturedIssuePhotoPolicy()

        XCTAssertEqual(policy.localIdentifier(for: observation, currentSessionID: sessionID), "/captured.jpg")
        XCTAssertNil(policy.localIdentifier(for: observation, currentSessionID: UUID()))
        XCTAssertNil(policy.localIdentifier(for: observation, currentSessionID: nil))
    }

    func testResolutionCaptureQualifiesButMissingOrBlankLinkedPhotoDoesNot() {
        let sessionID = UUID()
        let linked = Shot(imageLocalIdentifier: "  ")
        let resolved = Observation(
            propertyID: UUID(), linkedShotID: linked.id,
            resolvedInSessionID: sessionID, shots: [linked]
        )
        let policy = CapturedIssuePhotoPolicy()

        XCTAssertNil(policy.localIdentifier(for: resolved, currentSessionID: sessionID))
        let missing = Observation(
            propertyID: UUID(), linkedShotID: UUID(),
            updatedInSessionID: sessionID, shots: [linked]
        )
        XCTAssertNil(policy.localIdentifier(for: missing, currentSessionID: sessionID))
    }
}
