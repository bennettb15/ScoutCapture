import XCTest
@testable import ScoutCapture

final class MediaHydrationRequestIdentityTests: XCTestCase {
    func testSignatureSortsRequestsAndUsesSameKeyAsRetryTracking() {
        let propertyID = UUID()
        let sessionA = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let sessionB = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let shotA = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
        let shotB = UUID(uuidString: "10000000-0000-0000-0000-000000000002")!
        let first = FastLaneMediaRestoreRequest(
            propertyID: propertyID, sessionID: sessionA,
            shotID: shotA, relativePathOverride: nil
        )
        let second = FastLaneMediaRestoreRequest(
            propertyID: propertyID, sessionID: sessionB,
            shotID: shotB, relativePathOverride: nil
        )
        let identity = MediaHydrationRequestIdentity()

        XCTAssertEqual(identity.signature(for: [second, first]), identity.signature(for: [first, second]))
        XCTAssertEqual(identity.signature(for: [second, first]),
                       "\(identity.key(for: first)),\(identity.key(for: second))")
        XCTAssertEqual(identity.key(sessionID: sessionA, shotID: shotA), identity.key(for: first))
    }
}
