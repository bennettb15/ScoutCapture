import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotUploadRecoveryPolicyTests: XCTestCase {
    private func record(
        status: SnapshotUploadStatusRecord.Status,
        reason: String? = nil,
        triggerSource: String = "completeCurrentSessionWithoutZIP",
        orgID: UUID = UUID(),
        propertyID: UUID = UUID(),
        sessionID: UUID = UUID(),
        key: String = UUID().uuidString
    ) -> SnapshotUploadStatusRecord {
        SnapshotUploadStatusRecord(
            snapshotID: UUID(), organizationID: orgID,
            propertyID: propertyID, sessionID: sessionID,
            snapshotKind: "completed", trigger: "auto_completed_sealed_archive:\(triggerSource)",
            triggerSource: triggerSource, idempotencyKey: key,
            storagePath: "snapshots/test.json", generatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            status: status, reason: reason
        )
    }

    func testRecoverableStatesAndArchiveCreationFailure() {
        for status: SnapshotUploadStatusRecord.Status in [.queued, .uploading, .retryScheduled] {
            XCTAssertTrue(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
                for: record(status: status), existingIdempotencyKeys: [], uploadedRecords: []
            ))
        }
        XCTAssertTrue(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: record(status: .failed, reason: "archive_snapshot_creation_failed"),
            existingIdempotencyKeys: [], uploadedRecords: []
        ))
        XCTAssertFalse(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: record(status: .failed, reason: "storage_upload_failed"),
            existingIdempotencyKeys: [], uploadedRecords: []
        ))
        XCTAssertFalse(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: record(status: .uploaded), existingIdempotencyKeys: [], uploadedRecords: []
        ))
    }

    func testExistingOrUploadedSessionPreventsDuplicateRecovery() {
        let orgID = UUID(), propertyID = UUID(), sessionID = UUID()
        let candidate = record(status: .queued, orgID: orgID, propertyID: propertyID,
                               sessionID: sessionID, key: "checkpoint")
        let uploaded = record(status: .uploaded, orgID: orgID, propertyID: propertyID,
                              sessionID: sessionID, key: "different-checkpoint")
        XCTAssertFalse(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: candidate, existingIdempotencyKeys: ["checkpoint"], uploadedRecords: []
        ))
        XCTAssertFalse(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: candidate, existingIdempotencyKeys: [], uploadedRecords: [uploaded]
        ))
        XCTAssertTrue(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: candidate, existingIdempotencyKeys: [],
            uploadedRecords: [record(status: .uploaded, orgID: orgID, propertyID: UUID(), sessionID: sessionID)]
        ))
    }

    func testRecoveryIsLimitedToNoZipCompletionTrigger() {
        let candidate = record(status: .queued, triggerSource: "sealCurrentSessionForExportLater")
        XCTAssertFalse(SessionSnapshotUploadRecoveryPolicy.shouldRecoverMissingRetryItem(
            for: candidate, existingIdempotencyKeys: [], uploadedRecords: []
        ))
    }
}
