import Foundation

/// Stable, backend-neutral bytes used to hash a session snapshot before upload.
struct SessionSnapshotPayloadForChecksum: Codable {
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
    let sessionNotes: String?
    let rawSessionJSONSHA256: String
    let rawSessionJSONByteCount: Int
    let mediaManifest: [DraftCheckpointMediaManifestItem]
}

extension SessionSnapshotPayloadForChecksum {
    func encodedForChecksum() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}
