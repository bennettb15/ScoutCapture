import Foundation
import Supabase

struct SupabaseDraftCheckpointRepository: DraftCheckpointRepository {
    let client: SupabaseClient

    func insert(_ row: AppState.SessionSnapshotUploadRow) async throws {
        try await client.from("session_snapshots")
            .insert(row, returning: .minimal)
            .execute()
    }

    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [AppState.SessionSnapshotUploadRow] {
        var query = client.from("session_snapshots")
            .select("""
                id, org_id, property_id, session_id, snapshot_kind,
                snapshot_schema_version, session_metadata_schema_version,
                trigger, session_status, is_sealed, exported_at,
                first_delivered_at, re_export_expires_at,
                payload_storage_bucket, payload_storage_path, payload_byte_size,
                raw_session_json_sha256, snapshot_payload_sha256, manifest,
                shot_count, issue_count, guided_count, media_manifest_count,
                missing_local_originals_count, supabase_storage_metadata_count,
                created_by, updated_by, created_at
                """)
            .is("deleted_at", value: nil)
        if let snapshotID {
            query = query.eq("id", value: snapshotID.uuidString.lowercased())
        } else {
            if let propertyID {
                query = query.eq("property_id", value: propertyID.uuidString.lowercased())
            }
            if let sessionID {
                query = query.eq("session_id", value: sessionID.uuidString.lowercased())
            }
        }
        return try await query
            .order("created_at", ascending: false)
            .order("id", ascending: true)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }

    func claimRecoveredDraft(
        propertyID: UUID, sessionID: UUID, snapshotID: UUID, deviceID: String,
        missingOriginalShotCount: Int
    ) async throws -> String {
        try await (try client.rpc(
            "claim_verified_draft_recovery_v2",
            params: RecoveredDraftClaimPayload(
                targetPropertyID: propertyID, targetSessionID: sessionID,
                targetSnapshotID: snapshotID, targetDeviceID: deviceID,
                expectedMissingShotCount: missingOriginalShotCount
            )
        )).execute().value
    }

    func claimOpenSavedDraftCapture(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String {
        try await (try client.rpc(
            "claim_open_saved_draft_capture",
            params: SavedDraftOccupancyReleasePayload(
                targetPropertyID: propertyID,
                targetSessionID: sessionID,
                targetDeviceID: deviceID
            )
        )).execute().value
    }

    func releaseSavedDraftCaptureOccupancy(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String {
        try await (try client.rpc(
            "release_saved_draft_capture_occupancy",
            params: SavedDraftOccupancyReleasePayload(
                targetPropertyID: propertyID,
                targetSessionID: sessionID,
                targetDeviceID: deviceID
            )
        )).execute().value
    }

    func count(sessionID: UUID) async throws -> Int {
        let rows: [SnapshotID] = try await client.from("session_snapshots")
            .select("id")
            .eq("session_id", value: sessionID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute()
            .value
        return rows.count
    }
}

private struct SnapshotID: Decodable {
    let id: UUID
}

private struct RecoveredDraftClaimPayload: Encodable {
    let targetPropertyID: UUID
    let targetSessionID: UUID
    let targetSnapshotID: UUID
    let targetDeviceID: String
    let expectedMissingShotCount: Int

    enum CodingKeys: String, CodingKey {
        case targetPropertyID = "target_property_id"
        case targetSessionID = "target_session_id"
        case targetSnapshotID = "target_snapshot_id"
        case targetDeviceID = "target_device_id"
        case expectedMissingShotCount = "expected_missing_shot_count"
    }
}

private struct SavedDraftOccupancyReleasePayload: Encodable {
    let targetPropertyID: UUID
    let targetSessionID: UUID
    let targetDeviceID: String

    enum CodingKeys: String, CodingKey {
        case targetPropertyID = "target_property_id"
        case targetSessionID = "target_session_id"
        case targetDeviceID = "target_device_id"
    }
}
