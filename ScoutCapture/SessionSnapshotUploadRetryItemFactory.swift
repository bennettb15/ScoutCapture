import Foundation

/// Creates durable upload work with the same checkpoint identity across initial and recovered attempts.
struct SessionSnapshotUploadRetryItemFactory {
    static func forCompletedSession(
        _ session: Session,
        orgID: UUID,
        triggerSource: String,
        archivePath: String,
        storageBucket: String,
        storagePath: String,
        snapshotID: UUID,
        generatedAt: Date,
        sourceDeviceID: String?
    ) -> SnapshotUploadRetryWorkItem {
        SnapshotUploadRetryWorkItem(
            snapshotID: snapshotID,
            organizationID: orgID,
            propertyID: session.propertyID,
            sessionID: session.id,
            snapshotKind: "completed",
            trigger: "auto_completed_sealed_archive:\(triggerSource)",
            triggerSource: triggerSource,
            archivePath: archivePath,
            storageBucket: storageBucket,
            storagePath: storagePath,
            generatedAt: generatedAt,
            sourceDeviceID: sourceDeviceID,
            idempotencyKey: SessionSnapshotCheckpointIdentity.key(
                session: session, triggerSource: triggerSource
            )
        )
    }

    static func fromStatusRecord(
        _ record: SnapshotUploadStatusRecord,
        archivePath: String,
        storageBucket: String,
        sourceDeviceID: String?,
        recoveredAt: Date
    ) -> SnapshotUploadRetryWorkItem {
        SnapshotUploadRetryWorkItem(
            snapshotID: record.snapshotID,
            organizationID: record.organizationID,
            propertyID: record.propertyID,
            sessionID: record.sessionID,
            snapshotKind: record.snapshotKind,
            trigger: record.trigger,
            triggerSource: record.triggerSource,
            archivePath: archivePath,
            storageBucket: storageBucket,
            storagePath: record.storagePath,
            generatedAt: record.generatedAt,
            sourceDeviceID: sourceDeviceID,
            idempotencyKey: record.idempotencyKey,
            createdAt: record.generatedAt,
            updatedAt: recoveredAt
        )
    }
}
