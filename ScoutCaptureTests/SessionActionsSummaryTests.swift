import XCTest
@testable import ScoutCapture

final class SessionActionsSummaryTests: XCTestCase {
    private func summary(
        sessionType: SessionType = .fullDocumentation,
        mode: FullDocumentationMode = .completeCapture,
        hasBaseline: Bool = true,
        captured: Int = 1,
        guidedRemaining: Int = 0,
        flaggedRemaining: Int = 0,
        sealed: Bool = false,
        delivered: Date? = nil,
        pendingSelectedPhoto: Bool = false
    ) -> SessionActionsSummary {
        SessionActionsSummary(
            guidedRemainingCount: guidedRemaining,
            flaggedRemainingCount: flaggedRemaining,
            hasBaseline: hasBaseline,
            currentSessionCaptureCount: captured,
            addedPhotoCount: captured,
            retakenPhotoCount: 0,
            isSessionSealed: sealed,
            firstDeliveredAt: delivered,
            reExportExpiresAt: nil,
            reExportEligibleNow: false,
            sessionType: sessionType,
            fullDocumentationMode: mode,
            hasPendingSelectedPhoto: pendingSelectedPhoto
        )
    }

    func testReadyDraftCanCompleteOrExportLater() {
        let ready = summary()
        XCTAssertTrue(ready.isCompletionEligible)
        XCTAssertTrue(ready.isExportActionEnabled)
        XCTAssertTrue(ready.isExportLaterEnabled)
        XCTAssertEqual(ready.exitActionTitle, "Exit as Draft")
        XCTAssertNil(ready.exportDisabledReason)

        let incomplete = summary(guidedRemaining: 1)
        XCTAssertFalse(incomplete.isExportActionEnabled)
        XCTAssertFalse(incomplete.isExportLaterEnabled)
    }

    func testSealedDeliveryStatesKeepExistingAvailability() {
        let undelivered = summary(sealed: true)
        XCTAssertTrue(undelivered.isExportActionEnabled)
        XCTAssertFalse(undelivered.isExportLaterEnabled)

        let delivered = summary(sealed: true, delivered: Date(timeIntervalSince1970: 100))
        XCTAssertFalse(delivered.isExportActionEnabled)
        XCTAssertFalse(delivered.isExportLaterEnabled)
        XCTAssertEqual(delivered.exportDisabledReason, "Re export window expired.")
    }

    func testPendingFollowUpPhotoBlocksCompletionWithExplanation() {
        let pending = summary(
            mode: .followUp, guidedRemaining: 2, flaggedRemaining: 1,
            pendingSelectedPhoto: true
        )
        XCTAssertFalse(pending.isCompletionEligible)
        XCTAssertFalse(pending.isExportActionEnabled)
        XCTAssertFalse(pending.isExportLaterEnabled)
        XCTAssertEqual(
            pending.exportDisabledReason,
            "Capture or cancel the selected photo before completing this Follow-Up."
        )
    }
}
