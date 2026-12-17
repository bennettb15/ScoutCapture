import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineReplaySelectionPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 1_000)
    private let organizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!

    private func mutation(
        id: String,
        operation: String = "upsert_property",
        status: OfflineQueuedMutation.Status = .pending,
        createdAt: Date? = nil
    ) -> OfflineQueuedMutation {
        let uuid = UUID(uuidString: id)!
        return OfflineQueuedMutation(
            id: uuid,
            entityType: "property",
            entityID: uuid,
            organizationID: organizationID,
            operation: operation,
            payloadData: Data(),
            idempotencyKey: uuid.uuidString,
            createdAt: createdAt ?? now,
            status: status
        )
    }

    func testEligibilityAndBackoffBoundaryPreserveQueueStates() {
        let pending = mutation(id: "00000000-0000-0000-0000-000000000001")
        var dueFailed = mutation(id: "00000000-0000-0000-0000-000000000002", status: .failed)
        dueFailed.nextAttemptAt = now
        var futureFailed = mutation(id: "00000000-0000-0000-0000-000000000003", status: .failed)
        futureFailed.nextAttemptAt = now.addingTimeInterval(1)
        var acknowledged = mutation(id: "00000000-0000-0000-0000-000000000004", status: .failed)
        acknowledged.acknowledgedAt = now
        let inFlight = mutation(id: "00000000-0000-0000-0000-000000000005", status: .inFlight)
        let completed = mutation(id: "00000000-0000-0000-0000-000000000006", status: .completed)

        let result = OfflineReplaySelectionPolicy.select(
            [futureFailed, inFlight, dueFailed, acknowledged, completed, pending],
            source: "manual",
            now: now,
            automaticLaunchAttemptLimit: 5
        )
        XCTAssertEqual(result.replayable.map(\.id), [pending.id, dueFailed.id])
        XCTAssertEqual(result.eligibleCount, 2)
        XCTAssertEqual(result.skippedBackoffCount, 1)
        XCTAssertEqual(result.cappedReplayCount, 0)
        XCTAssertNil(result.attemptLimit)
    }

    func testLaunchLimitAppliesAfterStableDateAndIDOrdering() {
        let later = mutation(id: "00000000-0000-0000-0000-000000000003", createdAt: now)
        let tieHigh = mutation(id: "00000000-0000-0000-0000-000000000002", createdAt: now.addingTimeInterval(-1))
        let tieLow = mutation(id: "00000000-0000-0000-0000-000000000001", createdAt: now.addingTimeInterval(-1))
        let result = OfflineReplaySelectionPolicy.select(
            [later, tieHigh, tieLow], source: "launch_pending",
            now: now, automaticLaunchAttemptLimit: 2
        )
        XCTAssertEqual(result.replayable.map(\.id), [tieLow.id, tieHigh.id])
        XCTAssertEqual(result.eligibleCount, 3)
        XCTAssertEqual(result.cappedReplayCount, 1)
        XCTAssertEqual(result.attemptLimit, 2)
    }

    func testNoteReplaySourceSelectsOnlyNotes() {
        let property = mutation(id: "00000000-0000-0000-0000-000000000001")
        let note = mutation(id: "00000000-0000-0000-0000-000000000002", operation: "add_issue_note")
        let result = OfflineReplaySelectionPolicy.select(
            [property, note], source: "app_issue_note_upload",
            now: now, automaticLaunchAttemptLimit: 5
        )
        XCTAssertEqual(result.replayable.map(\.id), [note.id])
    }

    func testReconnectImmediatelyRetriesOnlyUnsentNotesEvenDuringBackoff() {
        var failed = mutation(id: "00000000-0000-0000-0000-000000000001",
                              operation: "add_issue_note", status: .failed)
        failed.entityType = "guided_photo_notes"
        failed.nextAttemptAt = now.addingTimeInterval(30)
        let completed = mutation(id: "00000000-0000-0000-0000-000000000002",
                                 operation: "add_issue_note", status: .completed)
        let other = mutation(id: "00000000-0000-0000-0000-000000000003")
        let queue = [completed, failed, other]
        let normal = OfflineReplaySelectionPolicy.select(queue, source: "app_issue_note_guided_open",
                                                        now: now, automaticLaunchAttemptLimit: 5)
        XCTAssertTrue(normal.replayable.isEmpty)
        let reconnect = OfflineReplaySelectionPolicy.select(
            queue, source: OfflineReplaySelectionPolicy.noteReconnectSource,
            now: now, automaticLaunchAttemptLimit: 5
        )
        XCTAssertEqual(reconnect.replayable, [failed])
    }

    func testRetryIntervalsMatchSavedQueueSchedule() {
        XCTAssertEqual((-1...5).map { OfflineReplaySelectionPolicy.backoffInterval(forAttemptCount: $0) },
                       [0, 0, 30, 120, 600, 1800, 1800])
    }
}
