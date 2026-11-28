import Foundation

// Shot table reads are expressed as feature operations so callers do not build
// Supabase queries. The existing record shapes preserve 1.3 decoding parity.
struct ShotStorageReadRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let sessionID: UUID?
    let createdAt: Date?
    let updatedAt: Date?
    let updatedBy: UUID?
    let revision: Int64?
    let deletedAt: Date?
    let building: String?
    let elevation: String?
    let detailType: String?
    let angleIndex: Int?
    let shotKey: String?
    let logicalShotIdentity: String?
    let captureKind: String?
    let firstCaptureKind: String?
    let isGuided: Bool?
    let isFlagged: Bool?
    let issueID: UUID?
    let issueStatus: String?
    let trade: String?
    let reason: String?
    let priority: String?
    let captureMode: String?
    let lens: String?
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let imageWidth: Int?
    let imageHeight: Int?
    let storageBucket: String?
    let storagePath: String?
    let checksumSHA256: String?
    let byteSize: Int?
    let uploadState: String
    let uploadAttempts: Int
    let lastUploadError: String?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
        case revision
        case deletedAt = "deleted_at"
        case building
        case elevation
        case detailType = "detail_type"
        case angleIndex = "angle_index"
        case shotKey = "shot_key"
        case logicalShotIdentity = "logical_shot_identity"
        case captureKind = "capture_kind"
        case firstCaptureKind = "first_capture_kind"
        case isGuided = "is_guided"
        case isFlagged = "is_flagged"
        case issueID = "issue_id"
        case issueStatus = "issue_status"
        case trade
        case reason
        case priority
        case captureMode = "capture_mode"
        case lens
        case latitude
        case longitude
        case accuracyMeters = "accuracy_meters"
        case imageWidth = "image_width"
        case imageHeight = "image_height"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case checksumSHA256 = "checksum_sha256"
        case byteSize = "byte_size"
        case uploadState = "upload_state"
        case uploadAttempts = "upload_attempts"
        case lastUploadError = "last_upload_error"
    }
}

struct DivergenceRemoteShotRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let sessionID: UUID?
    let uploadState: String?
    let storagePath: String?
    let uploadAttempts: Int?
    let lifecycleState: String?
    let supersededByShotID: UUID?
    let supersedesShotID: UUID?
    let replacementReason: String?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case uploadState = "upload_state"
        case storagePath = "storage_path"
        case uploadAttempts = "upload_attempts"
        case lifecycleState = "lifecycle_state"
        case supersededByShotID = "superseded_by_shot_id"
        case supersedesShotID = "supersedes_shot_id"
        case replacementReason = "replacement_reason"
        case deletedAt = "deleted_at"
    }
}

struct RemoteOnlySessionDetailShotRecord: Decodable {
    let id: UUID
    let sessionID: UUID?
    let storageBucket: String?
    let storagePath: String?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case sessionID = "session_id"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case deletedAt = "deleted_at"
    }
}

struct CanonicalReadRemoteShotRecord: Decodable {
    let id: UUID
    let sessionID: UUID?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case sessionID = "session_id"
        case deletedAt = "deleted_at"
    }
}

struct ShotIdentityReadRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let sessionID: UUID
    let storageBucket: String?
    let storagePath: String?
    let checksumSHA256: String?
    let uploadState: String

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case sessionID = "session_id"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case checksumSHA256 = "checksum_sha256"
        case uploadState = "upload_state"
    }
}

struct ShotFinalizeReadinessRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let sessionID: UUID
    let storageBucket: String?
    let storagePath: String?
    let checksumSHA256: String?
    let byteSize: Int?
    let uploadState: String

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case sessionID = "session_id"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case checksumSHA256 = "checksum_sha256"
        case byteSize = "byte_size"
        case uploadState = "upload_state"
    }
}

protocol ShotReadRepository {
    func divergence(organizationID: UUID) async throws -> [DivergenceRemoteShotRecord]
    func remoteOnlyDetails(organizationID: UUID) async throws -> [RemoteOnlySessionDetailShotRecord]
    func canonical(organizationID: UUID, sessionID: UUID?) async throws -> [CanonicalReadRemoteShotRecord]
    func identities(organizationID: UUID, sessionID: UUID?) async throws -> [ShotIdentityReadRecord]
    func identity(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotIdentityReadRecord?
    func finalizeReadiness(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord?
    func finalizeReadiness(storageBucket: String, storagePath: String, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord?
    func storageMetadata(shotID: UUID, sessionID: UUID?, organizationID: UUID) async throws -> ShotStorageReadRecord?
    func reportPackageShots(propertyID: UUID, sessionID: UUID) async throws -> [ShotStorageReadRecord]
    func metadata(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteShotMetadataRecord]
    func metadataPage(organizationID: UUID, propertyID: UUID, offset: Int, pageSize: Int) async throws -> [RemoteShotMetadataRecord]
}
