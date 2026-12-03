import Foundation

/// Selects status records that may safely recreate retry work after an interrupted upload.
struct SessionSnapshotUploadRecoveryPolicy {
    static func shouldRecoverMissingRetryItem(
        for candidate: SnapshotUploadStatusRecord,
        existingIdempotencyKeys: Set<String>,
        uploadedRecords: [SnapshotUploadStatusRecord]
    ) -> Bool {
        guard candidate.triggerSource == "completeCurrentSessionWithoutZIP" else { return false }
        guard canRecover(candidate) else { return false }
        guard !existingIdempotencyKeys.contains(candidate.idempotencyKey) else { return false }
        return !uploadedRecords.contains { record in
            record.status == .uploaded &&
            record.organizationID == candidate.organizationID &&
            record.propertyID == candidate.propertyID &&
            record.sessionID == candidate.sessionID
        }
    }

    private static func canRecover(_ record: SnapshotUploadStatusRecord) -> Bool {
        switch record.status {
        case .queued, .uploading, .retryScheduled:
            return true
        case .failed:
            return record.reason == "archive_snapshot_creation_failed"
        case .uploaded:
            return false
        }
    }
}
