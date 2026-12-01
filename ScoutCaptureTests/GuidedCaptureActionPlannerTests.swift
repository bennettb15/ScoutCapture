import XCTest
@testable import ScoutCapture

final class GuidedCaptureActionPlannerTests: XCTestCase {
    private let planner: any GuidedCaptureActionPlanning = GuidedCaptureActionPlanner()
    private let fallback = GuidedCaptureFallback(
        building: "B2", elevation: "North", detailType: "Overview"
    )

    private func shot(
        id: UUID = UUID(),
        completed: Bool = false,
        building: String? = "B1",
        elevation: String? = "Interior",
        detail: String? = "Kitchen",
        angle: Int? = 2
    ) -> GuidedShot {
        GuidedShot(
            id: id, title: "Test", building: building,
            targetElevation: elevation, detailType: detail,
            angleIndex: angle, isCompleted: completed
        )
    }

    private func plan(
        _ guided: GuidedShot,
        request: GuidedCaptureRequest = .select,
        mode: FullDocumentationMode = .completeCapture,
        evidence: GuidedCaptureEvidence = .none
    ) -> GuidedCaptureDecision {
        planner.plan(
            request: request,
            guidedShot: guided,
            sessionType: .fullDocumentation,
            fullDocumentationMode: mode,
            evidence: evidence,
            fallback: fallback
        )
    }

    func testPendingRowArmsNewCaptureWithGuidedMetadata() {
        let guided = shot()
        guard case let .arm(result) = plan(guided) else {
            return XCTFail("Expected new guided capture")
        }
        XCTAssertEqual(result.guidedID, guided.id)
        XCTAssertFalse(result.isRetake)
        XCTAssertEqual(result.building, "B1")
        XCTAssertEqual(result.elevation, "Interior")
        XCTAssertEqual(result.detailType, "Kitchen")
        XCTAssertEqual(result.angleIndex, 2)
        XCTAssertEqual(result.locationMode, "Interior")
        XCTAssertEqual(result.captureIntentSource, "guided")
    }

    func testCompletedRowBlocksNormalTapButExplicitRetakeArms() {
        let guided = shot(completed: true)
        XCTAssertEqual(plan(guided), .alreadyCaptured)
        guard case let .arm(result) = plan(guided, request: .retake) else {
            return XCTFail("Expected explicit retake")
        }
        XCTAssertTrue(result.isRetake)
        XCTAssertEqual(result.captureIntentSource, "retake")
    }

    func testFollowUpPriorCheckpointOnAnotherSessionBecomesRetake() {
        let guided = shot()
        let predecessor = UUID()
        let evidence = GuidedCaptureEvidence(
            priorCheckpointShotID: predecessor,
            currentSessionShotIDs: [],
            priorGuidedShotIDs: [],
            priorMetadataKeyMatches: false
        )
        guard case let .arm(result) = plan(guided, mode: .followUp, evidence: evidence) else {
            return XCTFail("Expected follow-up retake")
        }
        XCTAssertTrue(result.isRetake)
        let currentOnly = GuidedCaptureEvidence(
            priorCheckpointShotID: predecessor,
            currentSessionShotIDs: [predecessor],
            priorGuidedShotIDs: [],
            priorMetadataKeyMatches: false
        )
        guard case let .arm(currentResult) = plan(guided, mode: .followUp, evidence: currentOnly) else {
            return XCTFail("Expected new capture when predecessor is current")
        }
        XCTAssertFalse(currentResult.isRetake)
    }

    func testFollowUpPriorIdentityAndMetadataKeyBecomeRetakesOnlyInFollowUp() {
        let guided = shot()
        let evidence = GuidedCaptureEvidence(
            priorCheckpointShotID: nil,
            currentSessionShotIDs: [],
            priorGuidedShotIDs: [guided.id],
            priorMetadataKeyMatches: false
        )
        guard case let .arm(priorResult) = plan(guided, mode: .followUp, evidence: evidence) else {
            return XCTFail("Expected identity retake")
        }
        XCTAssertTrue(priorResult.isRetake)
        guard case let .arm(standardResult) = plan(guided, mode: .completeCapture, evidence: evidence) else {
            return XCTFail("Expected normal capture")
        }
        XCTAssertFalse(standardResult.isRetake)
        let keyEvidence = GuidedCaptureEvidence(
            priorCheckpointShotID: nil,
            currentSessionShotIDs: [],
            priorGuidedShotIDs: [],
            priorMetadataKeyMatches: true
        )
        guard case let .arm(keyResult) = plan(guided, mode: .followUp, evidence: keyEvidence) else {
            return XCTFail("Expected key-matched retake")
        }
        XCTAssertTrue(keyResult.isRetake)
    }

    func testMissingFieldsUseCurrentCameraMetadataAndValidAngle() {
        let guided = shot(building: " ", elevation: nil, detail: "", angle: 0)
        guard case let .arm(result) = plan(guided) else {
            return XCTFail("Expected capture with fallbacks")
        }
        XCTAssertEqual(result.building, "B2")
        XCTAssertEqual(result.elevation, "North")
        XCTAssertEqual(result.detailType, "Overview")
        XCTAssertEqual(result.angleIndex, 1)
        XCTAssertEqual(result.locationMode, "Exterior")
    }
}
