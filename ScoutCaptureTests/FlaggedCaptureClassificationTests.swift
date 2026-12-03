import XCTest
@testable import ScoutCapture

final class FlaggedCaptureClassificationTests: XCTestCase {
    func testNewIssueTakesPrecedenceOverRetakeAndFollowUp() {
        let result = FlaggedCaptureClassification.classify(
            status: .active, isNewIssue: true, isRetake: true, isFollowUp: true
        )
        XCTAssertEqual(result.issueStatus, Observation.Status.active.issueStatusValue)
        XCTAssertEqual(result.captureKind, "captured")
        XCTAssertEqual(result.firstCaptureKind, "captured")
    }

    func testRetakeTakesPrecedenceOverFollowUp() {
        let result = FlaggedCaptureClassification.classify(
            status: .active, isNewIssue: false, isRetake: true, isFollowUp: true
        )
        XCTAssertEqual(result.captureKind, "retake")
    }

    func testFollowUpAndReferenceRemainDistinct() {
        XCTAssertEqual(FlaggedCaptureClassification.classify(
            status: .active, isNewIssue: false, isRetake: false, isFollowUp: true
        ).captureKind, "follow_up_capture")
        XCTAssertEqual(FlaggedCaptureClassification.classify(
            status: .active, isNewIssue: false, isRetake: false, isFollowUp: false
        ).captureKind, "reference")
    }

    func testHistoricalTerminalStatusRetainsItsStatus() {
        let result = FlaggedCaptureClassification.classify(
            status: .resolved, isNewIssue: true, isRetake: true, isFollowUp: true
        )
        XCTAssertEqual(result.issueStatus, Observation.Status.resolved.issueStatusValue)
        XCTAssertEqual(result.captureKind, "resolved_capture")
    }
}
