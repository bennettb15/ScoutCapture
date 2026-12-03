import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotCheckpointIdentityTests: XCTestCase {
    private let propertyID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let sessionID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let endedAt = Date(timeIntervalSince1970: 1_700_000_000)

    private func session(
        exportedAt: Date? = nil,
        firstDeliveredAt: Date? = nil,
        isSealed: Bool = true
    ) -> Session {
        Session(
            id: sessionID, propertyID: propertyID, status: .completed,
            endedAt: endedAt, exportedAt: exportedAt,
            isSealed: isSealed, firstDeliveredAt: firstDeliveredAt
        )
    }

    func testSameCheckpointAndTriggerReuseCanonicalKey() {
        let first = SessionSnapshotCheckpointIdentity.key(session: session(), triggerSource: "completion")
        let retry = SessionSnapshotCheckpointIdentity.key(session: session(), triggerSource: "completion")
        XCTAssertEqual(first, retry)
        XCTAssertEqual(first,
            "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa|" +
            "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb|completion|completed|sealed|" +
            "2023-11-14T22:13:20Z|no-exported-at|no-first-delivered-at"
        )
    }

    func testCheckpointChangesWhenDeliveryStateOrTriggerChanges() {
        let original = SessionSnapshotCheckpointIdentity.key(session: session(), triggerSource: "completion")
        let exported = SessionSnapshotCheckpointIdentity.key(
            session: session(exportedAt: endedAt.addingTimeInterval(60)), triggerSource: "completion"
        )
        let delivered = SessionSnapshotCheckpointIdentity.key(
            session: session(firstDeliveredAt: endedAt.addingTimeInterval(120)), triggerSource: "completion"
        )
        let unsealed = SessionSnapshotCheckpointIdentity.key(
            session: session(isSealed: false), triggerSource: "completion"
        )
        let otherTrigger = SessionSnapshotCheckpointIdentity.key(
            session: session(), triggerSource: "archive"
        )
        XCTAssertEqual(Set([original, exported, delivered, unsealed, otherTrigger]).count, 5)
    }
}
