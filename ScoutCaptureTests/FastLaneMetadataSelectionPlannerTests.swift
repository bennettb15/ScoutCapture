import Foundation
import XCTest
@testable import ScoutCapture

final class FastLaneMetadataSelectionPlannerTests: XCTestCase {
    private let planner: any FastLaneMetadataSelectionPlanning = FastLaneMetadataSelectionPlanner()

    func testPickerFallsBackToAvailableExteriorFieldsAndBuilding() {
        let input = FastLaneMetadataSelectionInput(
            proposed: FastRuntimeCaptureMetadata(
                captureProfile: "commercial", locationMode: "Exterior", building: "B8",
                elevation: "Invalid", detailType: "Missing", trade: " masonry ", angleIndex: 2
            ),
            current: FastRuntimeCaptureMetadata(), fallbackProfile: .residential,
            buildingOptions: ["B2 - Building 2"], tradeOptions: ["Masonry"], isArmingGuided: false
        )
        let plan = planner.plan(input) { mode, profile in
            XCTAssertEqual(mode, "Exterior")
            XCTAssertEqual(profile, .commercial)
            return ["Overview", "Sidewalk"]
        }
        XCTAssertEqual(plan.profile, .commercial)
        XCTAssertEqual(plan.context.building, "B2")
        XCTAssertEqual(plan.context.elevation, "North")
        XCTAssertEqual(plan.context.detailType, "Overview")
        XCTAssertEqual(plan.context.trade, "Masonry")
        XCTAssertEqual(plan.context.angleIndex, 2)
    }

    func testGuidedArmingClearsOldIssueAndPreservesNewIssueReason() {
        let oldIssueID = UUID()
        let input = FastLaneMetadataSelectionInput(
            proposed: FastRuntimeCaptureMetadata(
                locationMode: "Interior", building: "B1", elevation: "South",
                detailType: "Kitchen", detailNote: "Damage", angleIndex: 1
            ),
            current: FastRuntimeCaptureMetadata(isFlagged: true, issueID: oldIssueID,
                                                issueStatus: "resolved", captureIntentSource: "issue"),
            fallbackProfile: .residential, buildingOptions: ["B1"], tradeOptions: [],
            isArmingGuided: true
        )
        let plan = planner.plan(input) { _, _ in ["Overview", "Kitchen"] }
        XCTAssertEqual(plan.locationMode, "Interior")
        XCTAssertEqual(plan.context.elevation, "Interior")
        XCTAssertEqual(plan.context.detailType, "Kitchen")
        XCTAssertEqual(plan.context.isGuided, true)
        XCTAssertEqual(plan.context.isFlagged, true)
        XCTAssertNil(plan.context.issueID)
        XCTAssertEqual(plan.context.issueStatus, Observation.Status.active.issueStatusValue)
    }
}
