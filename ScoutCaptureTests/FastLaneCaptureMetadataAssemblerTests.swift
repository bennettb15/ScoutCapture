import Foundation
import XCTest
@testable import ScoutCapture

final class FastLaneCaptureMetadataAssemblerTests: XCTestCase {
    private let assembler: any FastLaneCaptureMetadataAssembling = FastLaneCaptureMetadataAssembler()

    func testFlaggedCapturePreservesIssueAndDeviceMetadata() {
        let issueID = UUID()
        let priorShotID = UUID()
        let input = FastLaneCaptureMetadataInput(
            current: FastRuntimeCaptureMetadata(
                locationMode: "Exterior", building: "B2", elevation: "South", detailType: "Sidewalk",
                trade: "Masonry", detailNote: "Crack", priority: "Medium", angleIndex: 1,
                shotKey: "existing-shot"
            ),
            fallbackProfile: .commercial,
            angleIndex: 2,
            decision: FastLaneNextCaptureDecision(
                isGuided: false, isFlagged: true, issueID: issueID,
                issueStatus: Observation.Status.active.issueStatusValue, captureIntentSource: "flagged"
            ),
            supersedesShotID: priorShotID,
            propertyName: "Test Property", propertyAddress: "123 Main St",
            latitude: 40.1, longitude: -82.9, accuracyMeters: 5,
            captureMode: "normal", lens: "wide", appVersion: "2.0.0",
            osVersion: "26.0", deviceModel: "iPhone"
        )
        let result = assembler.assemble(input)
        XCTAssertEqual(result.captureProfile, CaptureProfile.commercial.rawValue)
        XCTAssertEqual(result.angleIndex, 2)
        XCTAssertEqual(result.shotKey, "existing-shot")
        XCTAssertEqual(result.trade, "Masonry")
        XCTAssertEqual(result.issueID, issueID)
        XCTAssertEqual(result.supersedesShotID, priorShotID)
        XCTAssertEqual(result.propertyAddress, "123 Main St")
        XCTAssertEqual(result.latitude, 40.1)
        XCTAssertEqual(result.captureMode, "normal")
        XCTAssertEqual(result.deviceModel, "iPhone")
    }

    func testOrdinaryCaptureOmitsTradeAndIssue() {
        let input = FastLaneCaptureMetadataInput(
            current: FastRuntimeCaptureMetadata(trade: "Masonry", angleIndex: 1),
            fallbackProfile: .residential,
            angleIndex: 1,
            decision: FastLaneNextCaptureDecision(
                isGuided: true, isFlagged: false, issueID: nil,
                issueStatus: nil, captureIntentSource: "free"
            ),
            supersedesShotID: nil,
            propertyName: nil, propertyAddress: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            captureMode: "normal", lens: nil, appVersion: nil,
            osVersion: "26.0", deviceModel: "iPad"
        )
        let result = assembler.assemble(input)
        XCTAssertEqual(result.captureProfile, CaptureProfile.residential.rawValue)
        XCTAssertEqual(result.isGuided, true)
        XCTAssertEqual(result.isFlagged, false)
        XCTAssertNil(result.trade)
        XCTAssertNil(result.issueID)
        XCTAssertNil(result.supersedesShotID)
    }
}
