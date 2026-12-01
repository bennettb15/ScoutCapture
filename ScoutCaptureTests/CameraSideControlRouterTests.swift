import XCTest
@testable import ScoutCapture

final class CameraSideControlRouterTests: XCTestCase {
    private let router: any CameraSideControlRouting = CameraSideControlRouter()

    private func state(
        initialSync: Bool = false,
        issueCount: Int = 0,
        cachedIssues: Int = 0,
        issueRefreshed: Bool = true,
        guidedRemaining: Int = 0,
        cachedGuided: Int = 0,
        guidedRefreshed: Bool = true
    ) -> CameraSideControlState {
        CameraSideControlState(
            initialReferenceSyncPending: initialSync,
            activeIssueCount: issueCount,
            cachedActiveIssueCount: cachedIssues,
            didRefreshIssuePayload: issueRefreshed,
            guidedRemainingCount: guidedRemaining,
            cachedGuidedCount: cachedGuided,
            didRefreshGuidedCounts: guidedRefreshed
        )
    }

    func testThreeControlsRouteToTheirPanels() {
        let populated = state(issueCount: 1, cachedGuided: 2)
        XCTAssertEqual(router.decide(controlID: "active_issues", sessionType: .fullDocumentation,
                                     state: populated), .activeIssues(loading: false))
        XCTAssertEqual(router.decide(controlID: "guided", sessionType: .fullDocumentation,
                                     state: populated), .guided(loading: false))
        XCTAssertEqual(router.decide(controlID: "checklist", sessionType: .fullDocumentation,
                                     state: populated), .coreChecklist)
    }

    func testPendingReferenceSyncOpensLoadingPanels() {
        let pending = state(initialSync: true)
        XCTAssertEqual(router.decide(controlID: "active_issues", sessionType: .fullDocumentation,
                                     state: pending), .activeIssues(loading: true))
        XCTAssertEqual(router.decide(controlID: "guided", sessionType: .fullDocumentation,
                                     state: pending), .guided(loading: true))
    }

    func testEmptyStateAfterRefreshShowsSpecificMessages() {
        let empty = state()
        XCTAssertEqual(router.decide(controlID: "active_issues", sessionType: .fullDocumentation,
                                     state: empty), .message("No active flagged issues"))
        XCTAssertEqual(router.decide(controlID: "guided", sessionType: .fullDocumentation,
                                     state: empty), .message("No guided photos"))
    }

    func testUnrefreshedPanelsOpenBeforeCountsArrive() {
        let unrefreshed = state(issueRefreshed: false, guidedRefreshed: false)
        XCTAssertEqual(router.decide(controlID: "active_issues", sessionType: .fullDocumentation,
                                     state: unrefreshed), .activeIssues(loading: false))
        XCTAssertEqual(router.decide(controlID: "guided", sessionType: .fullDocumentation,
                                     state: unrefreshed), .guided(loading: false))
    }

    func testPunchlistHidesGuidedAndCoreButKeepsActiveIssues() {
        let punch = state(issueCount: 1, cachedGuided: 1)
        XCTAssertEqual(router.decide(controlID: "guided", sessionType: .punchlistVisit,
                                     state: punch), .message("No guided requirements"))
        XCTAssertEqual(router.decide(controlID: "checklist", sessionType: .punchlistVisit,
                                     state: punch), .message("Checklist is not available for Punchlist Visit"))
        XCTAssertEqual(router.decide(controlID: "active_issues", sessionType: .punchlistVisit,
                                     state: punch), .activeIssues(loading: false))
        XCTAssertEqual(router.decide(controlID: "unknown", sessionType: .punchlistVisit,
                                     state: punch), .none)
    }
}
