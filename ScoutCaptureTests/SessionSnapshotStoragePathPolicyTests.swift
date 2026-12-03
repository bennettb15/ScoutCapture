import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotStoragePathPolicyTests: XCTestCase {
    func testCompletedSnapshotPathKeepsCanonicalLowercaseHierarchy() {
        let orgID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let propertyID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
        let snapshotID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!
        let path = SessionSnapshotStoragePathPolicy.path(
            orgID: orgID, propertyID: propertyID, sessionID: sessionID,
            snapshotKind: .completed, snapshotID: snapshotID
        )
        XCTAssertEqual(path,
            "orgs/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/" +
            "properties/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb/" +
            "sessions/cccccccc-cccc-cccc-cccc-cccccccccccc/" +
            "snapshots/completed/dddddddd-dddd-dddd-dddd-dddddddddddd.json"
        )
    }
}
