import Foundation

/// Stable snapshot envelope shared by preview, upload, and restore.
struct SnapshotEnvelope: Codable, Equatable, Identifiable {
    let id: UUID
    let snapshotSchemaVersion: Int
    let sessionMetadataSchemaVersion: Int?
    let trigger: String
    let generatedAt: Date
    let appVersion: String?
    let sourceDeviceID: String?
    let orgID: UUID?
    let propertyID: UUID
    let sessionID: UUID
    let sessionType: SessionType?
    let status: Session.Status
    let isSealed: Bool
    let exportedAt: Date?
    let firstDeliveredAt: Date?
    let reExportExpiresAt: Date?
    let actor: DraftCheckpointActorIdentity?
    let capturedBy: DraftCheckpointActorIdentity?
    let uploadedBy: DraftCheckpointActorIdentity?
    let shotCount: Int
    let issueCount: Int
    let guidedCount: Int
    let mediaManifestCount: Int
    let missingLocalOriginalsCount: Int
    let supabaseStorageMetadataCount: Int
    let rawSessionJSON: String
    let rawSessionJSONSHA256: String
    let snapshotPayloadSHA256: String
    let rawSessionJSONByteCount: Int
    let snapshotPayloadByteCount: Int
    let mediaManifest: [DraftCheckpointMediaManifestItem]
}

extension SnapshotEnvelope {
    static func from(
        payload: SessionSnapshotPayloadForChecksum,
        payloadData: Data,
        sha256Hex: (Data) -> String
    ) -> SnapshotEnvelope {
        SnapshotEnvelope(
            id: payload.sessionID,
            snapshotSchemaVersion: payload.snapshotSchemaVersion,
            sessionMetadataSchemaVersion: payload.sessionMetadataSchemaVersion,
            trigger: payload.trigger,
            generatedAt: payload.generatedAt,
            appVersion: payload.appVersion,
            sourceDeviceID: payload.sourceDeviceID,
            orgID: payload.orgID,
            propertyID: payload.propertyID,
            sessionID: payload.sessionID,
            sessionType: payload.sessionType,
            status: payload.status,
            isSealed: payload.isSealed,
            exportedAt: payload.exportedAt,
            firstDeliveredAt: payload.firstDeliveredAt,
            reExportExpiresAt: payload.reExportExpiresAt,
            actor: payload.actor,
            capturedBy: payload.capturedBy,
            uploadedBy: payload.uploadedBy,
            shotCount: payload.shotCount,
            issueCount: payload.issueCount,
            guidedCount: payload.guidedCount,
            mediaManifestCount: payload.mediaManifestCount,
            missingLocalOriginalsCount: payload.missingLocalOriginalsCount,
            supabaseStorageMetadataCount: payload.supabaseStorageMetadataCount,
            rawSessionJSON: payload.rawSessionJSON,
            rawSessionJSONSHA256: payload.rawSessionJSONSHA256,
            snapshotPayloadSHA256: sha256Hex(payloadData),
            rawSessionJSONByteCount: payload.rawSessionJSONByteCount,
            snapshotPayloadByteCount: payloadData.count,
            mediaManifest: payload.mediaManifest
        )
    }
}
