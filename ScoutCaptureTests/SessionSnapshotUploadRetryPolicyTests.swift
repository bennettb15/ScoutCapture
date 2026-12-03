import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotUploadRetryPolicyTests: XCTestCase {
    private func item() -> SnapshotUploadRetryWorkItem {
        SnapshotUploadRetryWorkItem(
            snapshotID: UUID(), organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "completed", trigger: "test", triggerSource: "test",
            archivePath: "/test/archive", storageBucket: "test", storagePath: "test/path.json",
            generatedAt: Date(timeIntervalSinceReferenceDate: 100), sourceDeviceID: "device",
            idempotencyKey: UUID().uuidString
        )
    }

    func testTransientFailureSchedulesBackoffAfterClearingPriorError() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let inFlight = SessionSnapshotUploadRetryPolicy.beginAttempt(item(), at: now)
        XCTAssertEqual(inFlight.status, .inFlight)
        XCTAssertEqual(inFlight.attemptCount, 1)
        XCTAssertNil(inFlight.nextAttemptAt)
        let failed = SessionSnapshotUploadRetryPolicy.failedAttempt(
            inFlight, error: NSError(domain: "test", code: 1),
            sanitizedMessage: "temporary failure", attemptedAt: now, updatedAt: now
        )
        XCTAssertEqual(failed.status, .failed)
        XCTAssertEqual(failed.lastError, "temporary failure")
        XCTAssertEqual(failed.nextAttemptAt, now.addingTimeInterval(30))
    }

    func testPreviewIntegrityFailureIsTerminalWithoutRetry() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let inFlight = SessionSnapshotUploadRetryPolicy.beginAttempt(item(), at: now)
        let failed = SessionSnapshotUploadRetryPolicy.failedAttempt(
            inFlight, error: SessionSnapshotPreviewFailure.sessionJSONIDMismatch,
            sanitizedMessage: "ignored", attemptedAt: now, updatedAt: now
        )
        XCTAssertEqual(failed.status, .terminalFailed)
        XCTAssertEqual(failed.lastError, "session_json_id_mismatch")
        XCTAssertNil(failed.nextAttemptAt)
    }
}
