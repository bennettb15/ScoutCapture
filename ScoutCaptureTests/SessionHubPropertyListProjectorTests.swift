import XCTest
@testable import ScoutCapture

final class SessionHubPropertyListProjectorTests: XCTestCase {
    private let projector: any SessionHubPropertyListProjecting = SessionHubPropertyListProjector()

    func testSearchMatchesNameClientOrAddressIgnoringCaseAndWhitespace() {
        let item = SessionHubPropertyListItem(
            name: " 2.0 Media Capture Test ", clientLine: "Client (Scout Dev 2 Test)",
            addressLine: "234 Buckeye Cir, Columbus, OH", hasDraft: false, hasPendingExport: false
        )
        XCTAssertTrue(projector.includes(item, query: " MEDIA ", filter: .all))
        XCTAssertTrue(projector.includes(item, query: "scout dev", filter: .all))
        XCTAssertTrue(projector.includes(item, query: "BUCKEYE", filter: .all))
        XCTAssertFalse(projector.includes(item, query: "Lancaster", filter: .all))
    }

    func testDraftAndPendingExportCounterFiltersRemainIndependent() {
        let draft = SessionHubPropertyListItem(
            name: "Draft", clientLine: nil, addressLine: nil,
            hasDraft: true, hasPendingExport: false
        )
        let pending = SessionHubPropertyListItem(
            name: "Pending", clientLine: nil, addressLine: nil,
            hasDraft: false, hasPendingExport: true
        )
        XCTAssertTrue(projector.includes(draft, query: "", filter: .drafts))
        XCTAssertFalse(projector.includes(draft, query: "", filter: .pendingExport))
        XCTAssertTrue(projector.includes(pending, query: "", filter: .pendingExport))
        XCTAssertFalse(projector.includes(pending, query: "", filter: .drafts))
    }
}
