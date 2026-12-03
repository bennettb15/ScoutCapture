import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotUploadRetrySelectionPolicyTests: XCTestCase {
    private func item(
        id: UUID = UUID(),
        status: SnapshotUploadRetryWorkItem.Status = .pending,
        createdAt: Date = Date(timeIntervalSinceReferenceDate: 100),
        nextAttemptAt: Date? = nil
    ) -> SnapshotUploadRetryWorkItem {
        SnapshotUploadRetryWorkItem(
            id: id, snapshotID: UUID(), organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "completed", trigger: "test", triggerSource: "test",
            archivePath: "/archive", storageBucket: "snapshots", storagePath: "path",
            generatedAt: createdAt, sourceDeviceID: "device", idempotencyKey: UUID().uuidString,
            createdAt: createdAt, nextAttemptAt: nextAttemptAt, status: status
        )
    }

    func testBackoffWaitsUntilDueAndTerminalWorkNeverReplays() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let future = item(status: .failed, nextAttemptAt: now.addingTimeInterval(30))
        let due = item(status: .failed, nextAttemptAt: now)
        XCTAssertTrue(SessionSnapshotUploadRetrySelectionPolicy.isWaitingForBackoff(future, now: now))
        XCTAssertFalse(SessionSnapshotUploadRetrySelectionPolicy.shouldReplay(future, now: now))
        XCTAssertTrue(SessionSnapshotUploadRetrySelectionPolicy.shouldReplay(due, now: now))
        XCTAssertTrue(SessionSnapshotUploadRetrySelectionPolicy.shouldReplay(item(), now: now))
        XCTAssertFalse(SessionSnapshotUploadRetrySelectionPolicy.shouldReplay(item(status: .inFlight), now: now))
        XCTAssertFalse(SessionSnapshotUploadRetrySelectionPolicy.shouldReplay(item(status: .terminalFailed), now: now))
    }

    func testOlderWorkRunsFirstWithStableIDTieBreak() {
        let early = Date(timeIntervalSinceReferenceDate: 100)
        let late = Date(timeIntervalSinceReferenceDate: 200)
        let lowID = item(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, createdAt: early)
        let highID = item(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, createdAt: early)
        let newest = item(createdAt: late)
        XCTAssertEqual(SessionSnapshotUploadRetrySelectionPolicy.ordered([newest, highID, lowID]).map(\.id),
                       [lowID.id, highID.id, newest.id])
    }
}
