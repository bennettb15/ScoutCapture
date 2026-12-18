import Foundation
import XCTest
@testable import ScoutCapture

final class FastLaneNextCaptureDecisionPlannerTests: XCTestCase {
    private let generatedIssueID = UUID()

    func testCameraProfileAndLocationLockOnlyForArmedShots() {
        XCTAssertFalse(FastLaneCaptureIntent.free.locksCameraSelection)
        XCTAssertTrue(FastLaneCaptureIntent.guided(UUID()).locksCameraSelection)
        XCTAssertTrue(FastLaneCaptureIntent.flagged(UUID()).locksCameraSelection)
        XCTAssertTrue(FastLaneCaptureIntent.retake(UUID()).locksCameraSelection)
    }

    private var planner: FastLaneNextCaptureDecisionPlanner {
        FastLaneNextCaptureDecisionPlanner(newIssueID: { self.generatedIssueID })
    }

    func testFreeFullSessionCreatesOrdinaryGuidedMaterialWithoutIssue() {
        let result = planner.decide(
            current: FastRuntimeCaptureMetadata(captureIntentSource: "free"),
            intent: .free,
            sessionType: .fullDocumentation
        )
        XCTAssertTrue(result.isGuided)
        XCTAssertFalse(result.isFlagged)
        XCTAssertNil(result.issueID)
        XCTAssertNil(result.issueStatus)
        XCTAssertEqual(result.captureIntentSource, "free")
    }

    func testPunchlistFreeCaptureDoesNotCreateGuidedMaterial() {
        let result = planner.decide(
            current: FastRuntimeCaptureMetadata(), intent: .free, sessionType: .punchlistVisit
        )
        XCTAssertFalse(result.isGuided)
        XCTAssertFalse(result.isFlagged)
    }

    func testGuidedIssueCreatesActiveIssueWithStableGeneratedIdentity() {
        let guidedID = UUID()
        let result = planner.decide(
            current: FastRuntimeCaptureMetadata(detailNote: "Damage"),
            intent: .guided(guidedID), sessionType: .fullDocumentation
        )
        XCTAssertTrue(result.isGuided)
        XCTAssertTrue(result.isFlagged)
        XCTAssertEqual(result.issueID, generatedIssueID)
        XCTAssertEqual(result.issueStatus, Observation.Status.active.issueStatusValue)
        XCTAssertEqual(result.captureIntentSource, "guided")
    }

    func testFlaggedCaptureReusesExistingIssueIdentity() {
        let issueID = UUID()
        let result = planner.decide(
            current: FastRuntimeCaptureMetadata(),
            intent: .flagged(issueID), sessionType: .fullDocumentation
        )
        XCTAssertFalse(result.isGuided)
        XCTAssertTrue(result.isFlagged)
        XCTAssertEqual(result.issueID, issueID)
        XCTAssertEqual(result.issueStatus, Observation.Status.active.issueStatusValue)
    }
}
