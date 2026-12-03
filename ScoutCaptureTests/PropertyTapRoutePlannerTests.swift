import XCTest
@testable import ScoutCapture

final class PropertyTapRoutePlannerTests: XCTestCase {
    private let planner: any PropertyTapRoutePlanning = PropertyTapRoutePlanner()

    func testUploadingOutranksAllOtherPropertyStates() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: true, hasPendingDeliverySession: true,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true
        )), .blockUploading)
    }

    func testPendingDeliveryOutranksExportBadgeAndDraft() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: true,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true
        )), .promptDelivery)
    }

    func testPendingExportBadgeUsesExistingGate() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true
        )), .openPendingExportGate)
    }

    func testFastDraftResumesBeforeOrdinaryDraftRoute() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: true, hasDraftBadge: true
        )), .resumeFastDraft)
    }

    func testNewPropertyChoosesSessionTypeAndExistingDraftOpens() {
        let newState = PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: false, hasDraftBadge: false
        )
        let existingState = PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: false, hasDraftBadge: true
        )
        XCTAssertEqual(planner.route(newState), .chooseSessionType)
        XCTAssertEqual(planner.route(existingState), .openExistingDraft)
    }
}
