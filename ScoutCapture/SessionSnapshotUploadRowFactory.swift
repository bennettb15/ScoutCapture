import Foundation

/// Maps a backend-neutral snapshot envelope to the durable checkpoint row.
struct SessionSnapshotUploadRowFactory {
    static func make(
        snapshotID: UUID,
        kind: String,
        orgID: UUID,
        envelope: SnapshotEnvelope,
        storageBucket: String,
        storagePath: String,
        actorUserID: UUID?
    ) -> DraftCheckpointRow {
        DraftCheckpointRow(
            id: snapshotID,
            orgID: orgID,
            propertyID: envelope.propertyID,
            sessionID: envelope.sessionID,
            snapshotKind: kind,
            snapshotSchemaVersion: envelope.snapshotSchemaVersion,
            sessionMetadataSchemaVersion: envelope.sessionMetadataSchemaVersion,
            trigger: envelope.trigger,
            sessionStatus: envelope.status.rawValue,
            isSealed: envelope.isSealed,
            exportedAt: envelope.exportedAt,
            firstDeliveredAt: envelope.firstDeliveredAt,
            reExportExpiresAt: envelope.reExportExpiresAt,
            payloadStorageBucket: storageBucket,
            payloadStoragePath: storagePath,
            payloadByteSize: envelope.snapshotPayloadByteCount,
            rawSessionJSONSHA256: envelope.rawSessionJSONSHA256,
            snapshotPayloadSHA256: envelope.snapshotPayloadSHA256,
            manifest: DraftCheckpointManifest(
                media: envelope.mediaManifest,
                actor: envelope.actor,
                capturedBy: envelope.capturedBy,
                uploadedBy: envelope.uploadedBy
            ),
            shotCount: envelope.shotCount,
            issueCount: envelope.issueCount,
            guidedCount: envelope.guidedCount,
            mediaManifestCount: envelope.mediaManifestCount,
            missingLocalOriginalsCount: envelope.missingLocalOriginalsCount,
            supabaseStorageMetadataCount: envelope.supabaseStorageMetadataCount,
            createdBy: actorUserID,
            updatedBy: actorUserID,
            createdAt: nil
        )
    }
}
