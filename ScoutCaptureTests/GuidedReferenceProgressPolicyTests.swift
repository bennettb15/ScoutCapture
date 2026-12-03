import XCTest
@testable import ScoutCapture

final class GuidedReferenceProgressPolicyTests: XCTestCase {
    func testCountsOnlyReferencedRowsCapturedOrSkippedInCurrentSession() {
        let sessionID = UUID()
        let capturedPhoto = Shot(imageLocalIdentifier: "/captured.jpg")
        let captured = GuidedShot(
            title: "Captured", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1, shot: capturedPhoto
        )
        let skipped = GuidedShot(
            title: "Skipped", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 2,
            skipReason: .obstructed, skipSessionID: sessionID
        )
        let oldSkip = GuidedShot(
            title: "Old skip", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 3,
            skipReason: .obstructed, skipSessionID: UUID()
        )
        let newShot = GuidedShot(
            title: "New", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 4, shot: Shot(imageLocalIdentifier: "/new.jpg")
        )
        let key = GuidedReferenceMatchPolicy()
        let references = Set([captured, skipped, oldSkip].map { key.key(for: $0) })

        let updated = GuidedReferenceProgressPolicy().updatedKeys(
            guidedShots: [captured, skipped, oldSkip, newShot],
            referenceKeys: references,
            currentSessionID: sessionID,
            isCaptured: { $0?.id == capturedPhoto.id || $0?.imageLocalIdentifier == "/new.jpg" }
        )

        XCTAssertEqual(updated, Set([key.key(for: captured), key.key(for: skipped)]))
    }
}
