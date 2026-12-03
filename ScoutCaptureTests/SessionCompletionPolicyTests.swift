import XCTest
@testable import ScoutCapture

final class SessionCompletionPolicyTests: XCTestCase {
    func testFullDocumentationNeedsBaselineAndCompletedChecklists() {
        XCTAssertFalse(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, hasBaseline: false,
            guidedRemainingCount: 0, flaggedRemainingCount: 0,
            currentSessionCaptureCount: 2
        ))
        XCTAssertFalse(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, hasBaseline: true,
            guidedRemainingCount: 1, flaggedRemainingCount: 0,
            currentSessionCaptureCount: 2
        ))
        XCTAssertTrue(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, hasBaseline: true,
            guidedRemainingCount: 0, flaggedRemainingCount: 0,
            currentSessionCaptureCount: 2
        ))
        XCTAssertTrue(SessionCompletionPolicy.hasOutstandingChecklistItems(
            sessionType: .fullDocumentation,
            guidedRemainingCount: 0, flaggedRemainingCount: 1
        ))
    }

    func testFollowUpRequiresCurrentPhotoAndNoPendingSelection() {
        XCTAssertFalse(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            hasBaseline: true, guidedRemainingCount: 2, flaggedRemainingCount: 2,
            currentSessionCaptureCount: 0
        ))
        XCTAssertFalse(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            hasBaseline: true, guidedRemainingCount: 2, flaggedRemainingCount: 2,
            currentSessionCaptureCount: 1, hasPendingSelectedPhoto: true
        ))
        XCTAssertTrue(SessionCompletionPolicy.canComplete(
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            hasBaseline: true, guidedRemainingCount: 2, flaggedRemainingCount: 2,
            currentSessionCaptureCount: 1
        ))
        XCTAssertFalse(SessionCompletionPolicy.hasOutstandingChecklistItems(
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            guidedRemainingCount: 2, flaggedRemainingCount: 2
        ))
    }

    func testPunchlistNeedsPhotoAndDoesNotBlockOnCarryoverItems() {
        XCTAssertFalse(SessionCompletionPolicy.canComplete(
            sessionType: .punchlistVisit, hasBaseline: false,
            guidedRemainingCount: 3, flaggedRemainingCount: 3,
            currentSessionCaptureCount: 0
        ))
        XCTAssertTrue(SessionCompletionPolicy.canComplete(
            sessionType: .punchlistVisit, hasBaseline: false,
            guidedRemainingCount: 3, flaggedRemainingCount: 3,
            currentSessionCaptureCount: 1
        ))
        XCTAssertFalse(SessionCompletionPolicy.hasOutstandingChecklistItems(
            sessionType: .punchlistVisit,
            guidedRemainingCount: 3, flaggedRemainingCount: 3
        ))
        XCTAssertEqual(SessionCompletionPolicy.actionTitle(sessionType: .punchlistVisit), "Complete Punchlist")
        XCTAssertEqual(SessionCompletionPolicy.actionTitle(sessionType: .fullDocumentation), "Complete Session")
    }
}
