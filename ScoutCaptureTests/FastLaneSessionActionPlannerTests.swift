import XCTest
@testable import ScoutCapture

final class FastLaneSessionActionPlannerTests: XCTestCase {
    private let planner: any FastLaneSessionActionPlanning = FastLaneSessionActionPlanner()

    private func input(
        sessionType: SessionType = .fullDocumentation,
        mode: FullDocumentationMode = .completeCapture,
        guided: Int = 0,
        flagged: Int = 0,
        photos: Int = 1,
        armed: Bool = false,
        running: Bool = false,
        complete: Bool = false,
        saving: Bool = false
    ) -> FastLaneSessionActionInput {
        FastLaneSessionActionInput(
            sessionType: sessionType,
            fullDocumentationMode: mode,
            guidedRemainingCount: guided,
            flaggedRemainingCount: flagged,
            currentSessionCaptureCount: photos,
            addedPhotoCount: 2,
            retakenPhotoCount: 1,
            isVerifyingClaim: false,
            isCaptureIntentArmed: armed,
            isCompletionRunning: running,
            isComplete: complete,
            isExiting: false,
            isSavingPhoto: saving,
            isCameraCapturing: false,
            completionStatusText: running ? "Uploading photos…" : nil
        )
    }

    func testFullSessionWithPhotoAndHandledChecklistCanComplete() {
        let plan = planner.plan(input())
        XCTAssertTrue(plan.canComplete)
        XCTAssertEqual(plan.exportActionTitle, "Complete Session")
        XCTAssertEqual(plan.exitActionTitle, "Exit as Draft")
        XCTAssertNil(plan.disabledReason)
    }

    func testNoPhotoExitsWithoutDraftAndCannotComplete() {
        let plan = planner.plan(input(photos: 0))
        XCTAssertFalse(plan.canComplete)
        XCTAssertEqual(plan.exitActionTitle, "Exit")
        XCTAssertEqual(plan.disabledReason, "Complete Session is disabled until at least one photo is captured.")
    }

    func testFullSessionReportsRemainingChecklistDebt() {
        let plan = planner.plan(input(guided: 2, flagged: 1))
        XCTAssertFalse(plan.canComplete)
        XCTAssertEqual(plan.guidedRemainingCount, 2)
        XCTAssertEqual(plan.flaggedRemainingCount, 1)
        XCTAssertEqual(plan.disabledReason, "Complete is disabled until remaining 1 flagged, 2 guided items are handled.")
    }

    func testFollowUpCarriesForwardChecklistButRequiresArmedCaptureToFinish() {
        let available = planner.plan(input(mode: .followUp, guided: 3, flagged: 4))
        XCTAssertTrue(available.canComplete)
        XCTAssertEqual(available.guidedRemainingCount, 0)
        XCTAssertEqual(available.flaggedRemainingCount, 0)
        XCTAssertEqual(available.addedPhotoCount, 2)
        XCTAssertEqual(available.retakenPhotoCount, 1)
        let armed = planner.plan(input(mode: .followUp, guided: 3, flagged: 4, armed: true))
        XCTAssertFalse(armed.canComplete)
        XCTAssertEqual(armed.disabledReason, "Capture or cancel the selected photo before completing this Follow-Up.")
    }

    func testPunchlistAllowsOpenIssuesButNeedsNewPhoto() {
        let available = planner.plan(input(sessionType: .punchlistVisit, flagged: 5))
        XCTAssertTrue(available.canComplete)
        XCTAssertEqual(available.exportActionTitle, "Complete Punchlist")
        let empty = planner.plan(input(sessionType: .punchlistVisit, flagged: 5, photos: 0))
        XCTAssertFalse(empty.canComplete)
        XCTAssertEqual(empty.disabledReason, "Complete Punchlist is disabled until at least one new photo is captured.")
    }

    func testBusyAndCompletedStatesTakePriority() {
        let saving = planner.plan(input(saving: true))
        XCTAssertFalse(saving.canComplete)
        XCTAssertEqual(saving.disabledReason, "Complete is disabled while the current photo is saving.")
        let running = planner.plan(input(running: true, saving: true))
        XCTAssertFalse(running.canComplete)
        XCTAssertEqual(running.disabledReason, "Uploading photos…")
        let completed = planner.plan(input(running: true, complete: true))
        XCTAssertFalse(completed.canComplete)
        XCTAssertEqual(completed.disabledReason, "Session already completed.")
    }
}
