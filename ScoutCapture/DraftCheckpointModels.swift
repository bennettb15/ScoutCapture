import Foundation

/// Backend-neutral models for durable session checkpoints.
struct DraftCheckpointActorIdentity: Codable, Equatable {
    let userID: UUID?
    let email: String?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case userId
        case email
    }

    init(userID: UUID?, email: String?) {
        self.userID = userID
        self.email = Self.trimmedNonEmpty(email)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userID = try container.decodeIfPresent(UUID.self, forKey: .userID)
            ?? container.decodeIfPresent(UUID.self, forKey: .userId)
        email = Self.trimmedNonEmpty(try container.decodeIfPresent(String.self, forKey: .email))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(userID, forKey: .userID)
        try container.encodeIfPresent(userID, forKey: .userId)
        try container.encodeIfPresent(email, forKey: .email)
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct DraftCheckpointMediaManifestItem: Codable, Equatable, Identifiable {
    let id: UUID
    let originalFilenamePreview: String?
    let originalRelativePathPresent: Bool
    let originalByteSize: Int?
    let localOriginalExists: Bool
    let storageBucketPresent: Bool
    let storagePathPresent: Bool
    let checksumPresent: Bool
    let storageByteSize: Int?
    let capturedByUserID: UUID?
    let capturedByEmail: String?
    let uploadedByUserID: UUID?
    let uploadedByEmail: String?
}

struct DraftCheckpointManifest: Codable, Equatable {
    let media: [DraftCheckpointMediaManifestItem]
    let actor: DraftCheckpointActorIdentity?
    let capturedBy: DraftCheckpointActorIdentity?
    let uploadedBy: DraftCheckpointActorIdentity?

    nonisolated init(
        media: [DraftCheckpointMediaManifestItem],
        actor: DraftCheckpointActorIdentity? = nil,
        capturedBy: DraftCheckpointActorIdentity? = nil,
        uploadedBy: DraftCheckpointActorIdentity? = nil
    ) {
        self.media = media
        self.actor = actor
        self.capturedBy = capturedBy
        self.uploadedBy = uploadedBy
    }
}

struct DraftCheckpointRow: Codable, Equatable, Identifiable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let snapshotKind: String
    let snapshotSchemaVersion: Int
    let sessionMetadataSchemaVersion: Int?
    let trigger: String
    let sessionStatus: String
    let isSealed: Bool
    let exportedAt: Date?
    let firstDeliveredAt: Date?
    let reExportExpiresAt: Date?
    let payloadStorageBucket: String
    let payloadStoragePath: String
    let payloadByteSize: Int
    let rawSessionJSONSHA256: String
    let snapshotPayloadSHA256: String
    let manifest: DraftCheckpointManifest
    let shotCount: Int
    let issueCount: Int
    let guidedCount: Int
    let mediaManifestCount: Int
    let missingLocalOriginalsCount: Int
    let supabaseStorageMetadataCount: Int
    let createdBy: UUID?
    let updatedBy: UUID?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case snapshotKind = "snapshot_kind"
        case snapshotSchemaVersion = "snapshot_schema_version"
        case sessionMetadataSchemaVersion = "session_metadata_schema_version"
        case trigger
        case sessionStatus = "session_status"
        case isSealed = "is_sealed"
        case exportedAt = "exported_at"
        case firstDeliveredAt = "first_delivered_at"
        case reExportExpiresAt = "re_export_expires_at"
        case payloadStorageBucket = "payload_storage_bucket"
        case payloadStoragePath = "payload_storage_path"
        case payloadByteSize = "payload_byte_size"
        case rawSessionJSONSHA256 = "raw_session_json_sha256"
        case snapshotPayloadSHA256 = "snapshot_payload_sha256"
        case manifest
        case shotCount = "shot_count"
        case issueCount = "issue_count"
        case guidedCount = "guided_count"
        case mediaManifestCount = "media_manifest_count"
        case missingLocalOriginalsCount = "missing_local_originals_count"
        case supabaseStorageMetadataCount = "supabase_storage_metadata_count"
        case createdBy = "created_by"
        case updatedBy = "updated_by"
        case createdAt = "created_at"
    }
}

