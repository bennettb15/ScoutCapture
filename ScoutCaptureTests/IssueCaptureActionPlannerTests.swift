import XCTest
@testable import ScoutCapture

final class IssueCaptureActionPlannerTests: XCTestCase {
    private let planner: any IssueCaptureActionPlanning = IssueCaptureActionPlanner()
    private let fallback = IssueCaptureFallback(
        building: "B2", elevation: "West", detailType: "Overview",
        detailNote: "Camera note", angleIndex: 3
    )

    func testSelectingIssueArmsItsMetadataAndCurrentReason() {
        let issue = Observation(
            propertyID: UUID(), statement: "Old statement", status: .active,
            building: "B1", targetElevation: "Interior", detailType: "Kitchen",
            priority: "Medium", trade: "Masonry", currentReason: "Updated reason"
        )
        let plan = planner.plan(request: .select, observation: issue, fallback: fallback)
        XCTAssertEqual(plan.issueID, issue.id)
        XCTAssertNil(plan.retakeIssueID)
        XCTAssertEqual(plan.captureIntentSource, "flagged")
        XCTAssertEqual(plan.locationMode, "Interior")
        XCTAssertEqual(plan.building, "B1")
        XCTAssertEqual(plan.elevation, "Interior")
        XCTAssertEqual(plan.detailType, "Kitchen")
        XCTAssertEqual(plan.trade, "Masonry")
        XCTAssertEqual(plan.priority, "Medium")
        XCTAssertEqual(plan.detailNote, "Updated reason")
        XCTAssertEqual(plan.angleIndex, 3)
        XCTAssertEqual(plan.issueStatus, "active")
    }

    func testRetakeKeepsIssueIdentityAndUsesRetakeSource() {
        let issue = Observation(
            propertyID: UUID(), statement: "Crack", status: .active,
            linkedShotID: UUID(), building: "B1", targetElevation: "North"
        )
        let plan = planner.plan(request: .retake, observation: issue, fallback: fallback)
        XCTAssertEqual(plan.issueID, issue.id)
        XCTAssertEqual(plan.retakeIssueID, issue.id)
        XCTAssertEqual(plan.captureIntentSource, "retake")
        XCTAssertEqual(plan.locationMode, "Exterior")
    }

    func testMissingClassificationUsesCameraFallbackAndPositiveAngle() {
        let issue = Observation(
            propertyID: UUID(), statement: "", status: .resolutionRequired,
            building: " ", targetElevation: nil, detailType: "",
            previousReason: "Previous reason"
        )
        let plan = planner.plan(
            request: .select, observation: issue,
            fallback: IssueCaptureFallback(
                building: "B2", elevation: "West", detailType: "Overview",
                detailNote: "Camera note", angleIndex: 0
            )
        )
        XCTAssertEqual(plan.building, "B2")
        XCTAssertEqual(plan.elevation, "West")
        XCTAssertEqual(plan.detailType, "Overview")
        XCTAssertEqual(plan.detailNote, "Previous reason")
        XCTAssertEqual(plan.angleIndex, 1)
        XCTAssertEqual(plan.issueStatus, "resolution_required")
    }
}
