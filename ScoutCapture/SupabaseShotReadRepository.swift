import Foundation
import Supabase

struct SupabaseShotReadRepository: ShotReadRepository {
    let client: SupabaseClient

    private func value(_ id: UUID) -> String { id.uuidString.lowercased() }

    private static let identityColumns = "id, org_id, session_id, storage_bucket, storage_path, checksum_sha256, upload_state"
    private static let readinessColumns = "id, org_id, session_id, storage_bucket, storage_path, checksum_sha256, byte_size, upload_state"
    private static let metadataColumns = "id, org_id, property_id, session_id, created_at, updated_at, updated_by, revision, deleted_at, building, elevation, detail_type, angle_index, shot_key, logical_shot_identity, capture_kind, first_capture_kind, is_guided, is_flagged, issue_id, issue_status, trade, reason, priority, capture_mode, lens, latitude, longitude, accuracy_meters, image_width, image_height, lifecycle_state, retired_at, retired_reason, retired_by, superseded_by_shot_id, supersedes_shot_id, replacement_reason, hidden_from_reports, hidden_from_gallery, lifecycle_updated_at, storage_bucket, storage_path, checksum_sha256, byte_size, upload_state, upload_attempts, last_upload_error"
    private static let storageColumns = "id, org_id, property_id, session_id, created_at, updated_at, updated_by, revision, deleted_at, building, elevation, detail_type, angle_index, shot_key, logical_shot_identity, capture_kind, first_capture_kind, is_guided, is_flagged, issue_id, issue_status, trade, reason, priority, capture_mode, lens, latitude, longitude, accuracy_meters, image_width, image_height, lifecycle_state, retired_at, retired_reason, retired_by, superseded_by_shot_id, supersedes_shot_id, replacement_reason, hidden_from_reports, hidden_from_gallery, lifecycle_updated_at, storage_bucket, storage_path, checksum_sha256, byte_size, upload_state, upload_attempts, last_upload_error"

    func divergence(organizationID: UUID) async throws -> [DivergenceRemoteShotRecord] {
        try await client.from("shots")
            .select("id, org_id, property_id, session_id, upload_state, storage_path, upload_attempts, lifecycle_state, superseded_by_shot_id, supersedes_shot_id, replacement_reason, deleted_at")
            .eq("org_id", value: value(organizationID))
            .limit(1_000).execute().value
    }

    func remoteOnlyDetails(organizationID: UUID) async throws -> [RemoteOnlySessionDetailShotRecord] {
        try await client.from("shots")
            .select("id, session_id, storage_bucket, storage_path, deleted_at")
            .eq("org_id", value: value(organizationID))
            .limit(5_000).execute().value
    }

    func canonical(organizationID: UUID, sessionID: UUID?) async throws -> [CanonicalReadRemoteShotRecord] {
        guard let sessionID else { return [] }
        return try await client.from("shots")
            .select("id, session_id, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("session_id", value: value(sessionID))
            .limit(5_000).execute().value
    }

    func identities(organizationID: UUID, sessionID: UUID?) async throws -> [ShotIdentityReadRecord] {
        var query = client.from("shots").select(Self.identityColumns)
            .eq("org_id", value: value(organizationID))
        if let sessionID { query = query.eq("session_id", value: value(sessionID)) }
        return try await query.execute().value
    }

    func identity(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotIdentityReadRecord? {
        let rows: [ShotIdentityReadRecord] = try await client.from("shots")
            .select(Self.identityColumns)
            .eq("id", value: value(shotID))
            .eq("org_id", value: value(organizationID))
            .eq("session_id", value: value(sessionID))
            .limit(1).execute().value
        return rows.first
    }

    func finalizeReadiness(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? {
        let rows: [ShotFinalizeReadinessRecord] = try await client.from("shots")
            .select(Self.readinessColumns)
            .eq("id", value: value(shotID))
            .eq("org_id", value: value(organizationID))
            .eq("session_id", value: value(sessionID))
            .limit(1).execute().value
        return rows.first
    }

    func finalizeReadiness(storageBucket: String, storagePath: String, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? {
        let rows: [ShotFinalizeReadinessRecord] = try await client.from("shots")
            .select(Self.readinessColumns)
            .eq("org_id", value: value(organizationID))
            .eq("storage_bucket", value: storageBucket)
            .eq("storage_path", value: storagePath)
            .limit(1).execute().value
        return rows.first
    }

    func storageMetadata(shotID: UUID, sessionID: UUID?, organizationID: UUID) async throws -> ShotStorageReadRecord? {
        var query = client.from("shots").select(Self.storageColumns)
            .eq("id", value: value(shotID))
            .eq("org_id", value: value(organizationID))
        if let sessionID { query = query.eq("session_id", value: value(sessionID)) }
        let rows: [ShotStorageReadRecord] = try await query.limit(1).execute().value
        return rows.first
    }

    func reportPackageShots(propertyID: UUID, sessionID: UUID) async throws -> [ShotStorageReadRecord] {
        try await client.from("shots")
            .select(Self.storageColumns)
            .eq("session_id", value: value(sessionID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .execute().value
    }

    func metadata(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteShotMetadataRecord] {
        try await client.from("shots")
            .select(Self.metadataColumns)
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .eq("session_id", value: value(sessionID))
            .is("deleted_at", value: nil)
            .execute().value
    }

    func metadataPage(organizationID: UUID, propertyID: UUID, offset: Int, pageSize: Int) async throws -> [RemoteShotMetadataRecord] {
        try await client.from("shots")
            .select(Self.metadataColumns)
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .order("updated_at", ascending: false)
            .order("id", ascending: true)
            .range(from: offset, to: offset + pageSize - 1)
            .execute().value
    }
}
