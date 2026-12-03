import XCTest
@testable import ScoutCapture

final class PropertyTapRoutePlannerTests: XCTestCase {
    private let planner: any PropertyTapRoutePlanning = PropertyTapRoutePlanner()

    func testUploadingOutranksAllOtherPropertyStates() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: true, hasPendingDeliverySession: true,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true, hasLocalDraftSession: false
        )), .blockUploading)
    }

    func testPendingDeliveryOutranksExportBadgeAndDraft() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: true,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true, hasLocalDraftSession: false
        )), .promptDelivery)
    }

    func testPendingExportBadgeUsesExistingGate() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: true, hasFastDraftResumeState: true, hasDraftBadge: true, hasLocalDraftSession: false
        )), .openPendingExportGate)
    }

    func testFastDraftResumesBeforeOrdinaryDraftRoute() {
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: true, hasDraftBadge: true, hasLocalDraftSession: false
        )), .resumeFastDraft)
    }

    func testNewPropertyChoosesSessionTypeAndExistingDraftOpens() {
        let newState = PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: false, hasDraftBadge: false, hasLocalDraftSession: false
        )
        let existingState = PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: false, hasDraftBadge: true, hasLocalDraftSession: true
        )
        XCTAssertEqual(planner.route(newState), .chooseSessionType)
        XCTAssertEqual(planner.route(existingState), .openExistingDraft)
        XCTAssertEqual(planner.route(PropertyTapRouteState(
            isCompletionUploading: false, hasPendingDeliverySession: false,
            hasPendingExportBadge: false, hasFastDraftResumeState: false,
            hasDraftBadge: true, hasLocalDraftSession: false
        )), .draftUnavailable)
    }
}
