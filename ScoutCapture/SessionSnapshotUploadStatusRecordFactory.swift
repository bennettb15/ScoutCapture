import Foundation

/// Maps snapshot upload work and completed-session events to the persisted status format.
struct SessionSnapshotUploadStatusRecordFactory {
    static func fromRetryItem(
        _ item: SnapshotUploadRetryWorkItem,
        status: SnapshotUploadStatusRecord.Status,
        reason: String? = nil,
        updatedAt: Date
    ) -> SnapshotUploadStatusRecord {
        SnapshotUploadStatusRecord(
            snapshotID: item.snapshotID,
            organizationID: item.organizationID,
            propertyID: item.propertyID,
            sessionID: item.sessionID,
            snapshotKind: item.snapshotKind,
            trigger: item.trigger,
            triggerSource: item.triggerSource,
            idempotencyKey: item.idempotencyKey,
            storagePath: item.storagePath,
            generatedAt: item.generatedAt,
            status: status,
            reason: reason,
            updatedAt: updatedAt
        )
    }

    static func forFastRuntimeCompletion(
        _ cloudStatus: SnapshotCloudStatus,
        storagePath: String
    ) -> SnapshotUploadStatusRecord {
        SnapshotUploadStatusRecord(
            snapshotID: cloudStatus.snapshotID,
            organizationID: cloudStatus.organizationID,
            propertyID: cloudStatus.propertyID,
            sessionID: cloudStatus.sessionID,
            snapshotKind: "completed",
            trigger: "fast_lane_report_handoff",
            triggerSource: cloudStatus.triggerSource,
            idempotencyKey: "fast_lane_report_handoff:\(cloudStatus.organizationID.uuidString.lowercased()):\(cloudStatus.propertyID.uuidString.lowercased()):\(cloudStatus.sessionID.uuidString.lowercased())",
            storagePath: storagePath,
            generatedAt: cloudStatus.generatedAt,
            status: SnapshotCloudStatusProjector.statusRecordStatus(for: cloudStatus.state),
            reason: cloudStatus.reason,
            updatedAt: cloudStatus.updatedAt
        )
    }

    static func forCompletedSession(
        _ session: Session,
        orgID: UUID,
        triggerSource: String,
        snapshotID: UUID,
        storagePath: String,
        generatedAt: Date,
        status: SnapshotUploadStatusRecord.Status,
        reason: String? = nil
    ) -> SnapshotUploadStatusRecord {
        SnapshotUploadStatusRecord(
            snapshotID: snapshotID,
            organizationID: orgID,
            propertyID: session.propertyID,
            sessionID: session.id,
            snapshotKind: "completed",
            trigger: "auto_completed_sealed_archive:\(triggerSource)",
            triggerSource: triggerSource,
            idempotencyKey: SessionSnapshotCheckpointIdentity.key(session: session, triggerSource: triggerSource),
            storagePath: storagePath,
            generatedAt: generatedAt,
            status: status,
            reason: reason,
            updatedAt: generatedAt
        )
    }
}
