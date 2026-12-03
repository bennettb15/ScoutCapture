import XCTest
@testable import ScoutCapture

final class CurrentSessionCaptureTimePolicyTests: XCTestCase {
    func testUsesInclusiveSessionBoundsAndAllowsOpenDraftCaptures() {
        let start = Date(timeIntervalSince1970: 100)
        let end = Date(timeIntervalSince1970: 200)
        let completed = Session(propertyID: UUID(), startedAt: start, endedAt: end)
        let draft = Session(propertyID: UUID(), startedAt: start)
        let policy = CurrentSessionCaptureTimePolicy()

        XCTAssertFalse(policy.contains(Date(timeIntervalSince1970: 99), session: completed))
        XCTAssertTrue(policy.contains(start, session: completed))
        XCTAssertTrue(policy.contains(end, session: completed))
        XCTAssertFalse(policy.contains(Date(timeIntervalSince1970: 201), session: completed))
        XCTAssertTrue(policy.contains(Date(timeIntervalSince1970: 201), session: draft))
        XCTAssertFalse(policy.contains(start, session: nil))
    }
}
