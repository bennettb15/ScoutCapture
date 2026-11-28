import Foundation

// Records keep the existing shot-row field shape while storage and feature
// models are extracted in their own later slices.
struct ShotStorageWriteRecord: Encodable, Sendable, Equatable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID?
    let sessionID: UUID
    let storageBucket: String?
    let storagePath: String?
    let checksumSHA256: String?
    let byteSize: Int?
    let uploadState: String
    let uploadAttempts: Int
    let lastUploadError: String?
    let updatedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case checksumSHA256 = "checksum_sha256"
        case byteSize = "byte_size"
        case uploadState = "upload_state"
        case uploadAttempts = "upload_attempts"
        case lastUploadError = "last_upload_error"
        case updatedBy = "updated_by"
    }
}

struct ShotRichWriteRecord: Encodable, Sendable, Equatable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let shotType: String?
    let position: Int?
    let capturedAt: String?
    let building: String?
    let elevation: String?
    let detailType: String?
    let angleIndex: Int?
    let shotKey: String?
    let logicalShotIdentity: String?
    let captureKind: String?
    let firstCaptureKind: String?
    let isGuided: Bool
    let isFlagged: Bool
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
    let lifecycleState: String?
    let retiredAt: String?
    let retiredReason: String?
    let retiredBy: UUID?
    let supersededByShotID: UUID?
    let supersedesShotID: UUID?
    let replacementReason: String?
    let hiddenFromReports: Bool?
    let hiddenFromGallery: Bool?
    let lifecycleUpdatedAt: String?
    let uploadState: String?
    let uploadAttempts: Int?
    let updatedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case shotType = "shot_type"
        case position
        case capturedAt = "captured_at"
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
        case lifecycleState = "lifecycle_state"
        case retiredAt = "retired_at"
        case retiredReason = "retired_reason"
        case retiredBy = "retired_by"
        case supersededByShotID = "superseded_by_shot_id"
        case supersedesShotID = "supersedes_shot_id"
        case replacementReason = "replacement_reason"
        case hiddenFromReports = "hidden_from_reports"
        case hiddenFromGallery = "hidden_from_gallery"
        case lifecycleUpdatedAt = "lifecycle_updated_at"
        case uploadState = "upload_state"
        case uploadAttempts = "upload_attempts"
        case updatedBy = "updated_by"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(orgID, forKey: .orgID)
        try c.encode(propertyID, forKey: .propertyID)
        try c.encode(sessionID, forKey: .sessionID)
        try c.encodeIfPresent(shotType, forKey: .shotType)
        try c.encodeIfPresent(position, forKey: .position)
        try c.encodeIfPresent(capturedAt, forKey: .capturedAt)
        try c.encodeIfPresent(building, forKey: .building)
        try c.encodeIfPresent(elevation, forKey: .elevation)
        try c.encodeIfPresent(detailType, forKey: .detailType)
        try c.encodeIfPresent(angleIndex, forKey: .angleIndex)
        try c.encodeIfPresent(shotKey, forKey: .shotKey)
        try c.encodeIfPresent(logicalShotIdentity, forKey: .logicalShotIdentity)
        try c.encodeIfPresent(captureKind, forKey: .captureKind)
        try c.encodeIfPresent(firstCaptureKind, forKey: .firstCaptureKind)
        try c.encode(isGuided, forKey: .isGuided)
        try c.encode(isFlagged, forKey: .isFlagged)
        try c.encodeIfPresent(issueID, forKey: .issueID)
        try c.encodeIfPresent(issueStatus, forKey: .issueStatus)
        try c.encodeIfPresent(trade, forKey: .trade)
        try c.encodeIfPresent(reason, forKey: .reason)
        try c.encodeIfPresent(priority, forKey: .priority)
        try c.encodeIfPresent(captureMode, forKey: .captureMode)
        try c.encodeIfPresent(lens, forKey: .lens)
        try c.encodeIfPresent(latitude, forKey: .latitude)
        try c.encodeIfPresent(longitude, forKey: .longitude)
        try c.encodeIfPresent(accuracyMeters, forKey: .accuracyMeters)
        try c.encodeIfPresent(imageWidth, forKey: .imageWidth)
        try c.encodeIfPresent(imageHeight, forKey: .imageHeight)
        try c.encodeIfPresent(lifecycleState, forKey: .lifecycleState)
        try c.encodeIfPresent(retiredAt, forKey: .retiredAt)
        try c.encodeIfPresent(retiredReason, forKey: .retiredReason)
        try c.encodeIfPresent(retiredBy, forKey: .retiredBy)
        try c.encodeIfPresent(supersededByShotID, forKey: .supersededByShotID)
        try c.encodeIfPresent(supersedesShotID, forKey: .supersedesShotID)
        try c.encodeIfPresent(replacementReason, forKey: .replacementReason)
        try c.encodeIfPresent(hiddenFromReports, forKey: .hiddenFromReports)
        try c.encodeIfPresent(hiddenFromGallery, forKey: .hiddenFromGallery)
        try c.encodeIfPresent(lifecycleUpdatedAt, forKey: .lifecycleUpdatedAt)
        try c.encodeIfPresent(uploadState, forKey: .uploadState)
        try c.encodeIfPresent(uploadAttempts, forKey: .uploadAttempts)
        try c.encodeIfPresent(updatedBy, forKey: .updatedBy)
    }
}

struct ShotReclassificationFields: Sendable, Equatable {
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let shotKey: String
    let updatedAt: String
    let updatedBy: UUID?
}

protocol ShotWriteRepository {
    func upsertStorage(_ record: ShotStorageWriteRecord) async throws
    func writeRich(insert: ShotRichWriteRecord, update: ShotRichWriteRecord, allowInsert: Bool) async throws
    func reclassifyGuided(
        shotID: UUID,
        linkedShotID: UUID?,
        organizationID: UUID,
        propertyID: UUID,
        fields: ShotReclassificationFields
    ) async throws
    func reclassifyFlagged(
        observationID: UUID,
        linkedShotID: UUID?,
        organizationID: UUID,
        propertyID: UUID,
        fields: ShotReclassificationFields
    ) async throws
}
