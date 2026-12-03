import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointPolicyTests: XCTestCase {
    func testFingerprintIncludesRawSessionChecksumAndNotesExactly() {
        let identityHash: (Data) -> String = { String(decoding: $0, as: UTF8.self) }
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "note one", sha256Hex: identityHash
        ), "abc123|note one")
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: nil, sha256Hex: identityHash
        ), "abc123|")
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "", sha256Hex: identityHash
        ), "abc123|")
        XCTAssertNotEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "note two", sha256Hex: identityHash
        ), "abc123|note one")
    }

    func testRetryScheduleStopsAfterFourthFailureOrWhenOffline() {
        XCTAssertEqual((1...4).compactMap {
            DraftCheckpointPolicy.retryDelay(afterFailureCount: $0, isNetworkAvailable: true)
        }, [15, 30, 45, 60])
        XCTAssertNil(DraftCheckpointPolicy.retryDelay(afterFailureCount: 5, isNetworkAvailable: true))
        XCTAssertNil(DraftCheckpointPolicy.retryDelay(afterFailureCount: 1, isNetworkAvailable: false))
    }
}
