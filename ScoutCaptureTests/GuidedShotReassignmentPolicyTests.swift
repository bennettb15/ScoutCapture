import XCTest
@testable import ScoutCapture

final class GuidedShotReassignmentPolicyTests: XCTestCase {
    func testReassignmentTransfersCaptureAndClearsBothSkipStates() {
        let sessionID = UUID()
        let date = Date(timeIntervalSince1970: 100)
        let shot = Shot(imageLocalIdentifier: nil)
        let source = GuidedShot(
            title: "B1 North Overview",
            referenceImageLocalIdentifier: "source-photo",
            referenceImagePath: "source-path",
            shot: shot,
            isCompleted: true,
            skipReason: .obstructed,
            skipReasonNote: "old",
            skipSessionID: UUID()
        )
        let target = GuidedShot(
            title: "B1 South Overview",
            skipReason: .obstructed,
            skipReasonNote: "blocked",
            skipSessionID: UUID()
        )

        let result = GuidedShotReassignmentPolicy.reassign(
            [source, target], sourceID: source.id, targetID: target.id,
            sessionID: sessionID, now: date
        )

        XCTAssertEqual(result?[0].shot, nil)
        XCTAssertEqual(result?[0].isCompleted, false)
        XCTAssertNil(result?[0].skipReason)
        XCTAssertEqual(result?[0].reassignedToGuidedShotID, target.id)
        XCTAssertEqual(result?[0].reassignedInSessionID, sessionID)
        XCTAssertEqual(result?[1].shot, shot)
        XCTAssertEqual(result?[1].isCompleted, true)
        XCTAssertNil(result?[1].skipReason)
        XCTAssertNil(result?[1].skipReasonNote)
        XCTAssertNil(result?[1].skipSessionID)
        XCTAssertEqual(result?[1].referenceImageLocalIdentifier, "source-photo")
        XCTAssertEqual(result?[1].referenceImagePath, "source-path")
        XCTAssertEqual(result?[1].reassignedFromGuidedShotID, source.id)
        XCTAssertEqual(result?[1].reassignedAt, date)
    }

    func testMissingOrIdenticalTargetDoesNotChangeRows() {
        let source = GuidedShot(title: "Source")
        let target = GuidedShot(title: "Target")
        XCTAssertNil(GuidedShotReassignmentPolicy.reassign(
            [source, target], sourceID: source.id, targetID: source.id,
            sessionID: UUID()
        ))
        XCTAssertNil(GuidedShotReassignmentPolicy.reassign(
            [source, target], sourceID: source.id, targetID: UUID(),
            sessionID: UUID()
        ))
    }
}
