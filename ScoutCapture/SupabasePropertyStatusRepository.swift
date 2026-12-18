import Foundation
import Supabase

struct SupabasePropertyStatusRepository: PropertyStatusRepository {
    let client: SupabaseClient

    private static let columns = """
        property_id, org_id, status, active_session_id, draft_session_id,
        pending_export_session_id, last_exported_session_id, owner_user_id,
        owner_device_id, heartbeat_at, updated_at, updated_by, status_reason, revision
        """

    private var occupancyColumns: String {
        "property_id, org_id, occupied_by_user_id, occupied_by_device_id, occupied_at"
    }

    private struct PropertyStatusSessionRPCPayload: Encodable {
        let targetPropertyID: UUID
        let targetSessionID: UUID
        let targetDeviceID: String
        let targetStatusReason: String

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetSessionID = "target_session_id"
            case targetDeviceID = "target_device_id"
            case targetStatusReason = "target_status_reason"
        }
    }

    private struct PropertyStatusDeviceRPCPayload: Encodable {
        let targetPropertyID: UUID
        let targetDeviceID: String
        let targetStatusReason: String

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetDeviceID = "target_device_id"
            case targetStatusReason = "target_status_reason"
        }
    }

    private struct LightweightPropertyEntryStatusRPCPayload: Encodable {
        let targetPropertyID: UUID
        let targetDeviceID: String
        let targetSessionID: UUID?

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetDeviceID = "target_device_id"
            case targetSessionID = "target_session_id"
        }
    }

    private struct StalePropertyLockReleaseRPCPayload: Encodable {
        let targetPropertyID: UUID

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
        }
    }

    private struct PropertyStatusRebuildRPCPayload: Encodable {
        let targetPropertyID: UUID
        let targetStatusReason: String

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetStatusReason = "target_status_reason"
        }
    }

    private struct LocalDraftReleaseRPCPayload: Encodable {
        let targetPropertyID: UUID
        let targetSessionID: UUID
        let targetDeviceID: String

        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetSessionID = "target_session_id"
            case targetDeviceID = "target_device_id"
        }
    }

    private struct CaptureLeaseClaimPayload: Encodable {
        let targetPropertyID: UUID
        let targetDeviceID: String
        let targetDeviceLabel: String
        enum CodingKeys: String, CodingKey {
            case targetPropertyID = "target_property_id"
            case targetDeviceID = "target_device_id"
            case targetDeviceLabel = "target_device_label"
        }
    }

    private struct CaptureLeaseTokenPayload: Encodable {
        let targetDeviceID: String
        let targetGeneration: Int64
        enum CodingKeys: String, CodingKey {
            case targetDeviceID = "target_device_id"
            case targetGeneration = "target_generation"
        }
    }

    func claimCaptureLease(propertyID: UUID, deviceID: String, deviceLabel: String) async throws -> CaptureLeaseSnapshot {
        let payload = CaptureLeaseClaimPayload(targetPropertyID: propertyID,
            targetDeviceID: deviceID, targetDeviceLabel: deviceLabel)
        return try await (try client.rpc("claim_user_capture_lease", params: payload))
            .execute().value as CaptureLeaseSnapshot
    }

    func renewCaptureLease(deviceID: String, generation: Int64) async throws -> Bool {
        let payload = CaptureLeaseTokenPayload(targetDeviceID: deviceID, targetGeneration: generation)
        return try await (try client.rpc("renew_user_capture_lease", params: payload))
            .execute().value as Bool
    }

    func releaseCaptureLease(deviceID: String, generation: Int64) async throws -> Bool {
        let payload = CaptureLeaseTokenPayload(targetDeviceID: deviceID, targetGeneration: generation)
        return try await (try client.rpc("release_user_capture_lease", params: payload))
            .execute().value as Bool
    }

    func rebuild(propertyID: UUID, reason: String) async throws -> PropertyStatusSnapshot {
        let params = PropertyStatusRebuildRPCPayload(targetPropertyID: propertyID,
            targetStatusReason: reason)
        return try await (try client.rpc("rebuild_property_status", params: params))
            .execute().value as PropertyStatusSnapshot
    }

    func statuses(orgID: UUID, propertyIDs: [UUID]) async throws -> [PropertyStatusSnapshot] {
        let ids = Array(Set(propertyIDs)).map { $0.uuidString.lowercased() }.sorted()
        guard !ids.isEmpty else { return [] }
        return try await client.from("property_status")
            .select(Self.columns)
            .eq("org_id", value: orgID.uuidString.lowercased())
            .in("property_id", values: ids)
            .execute().value as [PropertyStatusSnapshot]
    }

    func status(propertyID: UUID) async throws -> PropertyStatusSnapshot? {
        let rows = try await client.from("property_status")
            .select(Self.columns)
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .limit(1).execute().value as [PropertyStatusSnapshot]
        return rows.first
    }

    func upsertOccupancy(_ occupancy: PropertyOccupancyWrite) async throws {
        try await client.from("property_session_occupancy")
            .upsert(occupancy, onConflict: "property_id", returning: .minimal).execute()
    }

    func deleteOccupancy(orgID: UUID, propertyID: UUID) async throws {
        try await client.from("property_session_occupancy")
            .delete(returning: .minimal)
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased()).execute()
    }

    func occupancy(orgID: UUID, propertyID: UUID) async throws -> PropertyOccupancySnapshot? {
        let rows = try await client.from("property_session_occupancy")
            .select(occupancyColumns)
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .limit(1).execute().value as [PropertyOccupancySnapshot]
        return rows.first
    }

    func occupancies(orgID: UUID) async throws -> [PropertyOccupancySnapshot] {
        try await client.from("property_session_occupancy")
            .select(occupancyColumns)
            .eq("org_id", value: orgID.uuidString.lowercased())
            .execute().value as [PropertyOccupancySnapshot]
    }

    func entryStatus(propertyID: UUID, sessionID: UUID?, deviceID: String) async throws -> PropertyEntrySnapshot? {
        let params = LightweightPropertyEntryStatusRPCPayload(targetPropertyID: propertyID,
            targetDeviceID: deviceID, targetSessionID: sessionID)
        let rows = try await (try client.rpc("get_or_claim_property_entry_status", params: params))
            .execute().value as [PropertyEntrySnapshot]
        return rows.first
    }

    func releaseStaleLock(propertyID: UUID) async throws -> String {
        let params = StalePropertyLockReleaseRPCPayload(targetPropertyID: propertyID)
        return try await (try client.rpc("release_stale_property_lock", params: params))
            .execute().value as String
    }

    func terminalDrafts(orgID: UUID, drafts: [DraftIdentity]) async throws -> [TerminalDraft] {
        struct Request: Encodable {
            let target_org_id: UUID
            let target_drafts: [DraftIdentity]
        }
        var rows: [TerminalDraft] = []
        for start in stride(from: 0, to: drafts.count, by: 100) {
            let params = Request(target_org_id: orgID, target_drafts: Array(drafts.dropFirst(start).prefix(100)))
            let batch: [TerminalDraft] = try await client.rpc("terminal_capture_drafts", params: params)
                .execute().value
            rows.append(contentsOf: batch)
        }
        return rows
    }

    func discardSavedDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot {
        let params = LocalDraftReleaseRPCPayload(targetPropertyID: propertyID,
            targetSessionID: sessionID, targetDeviceID: deviceID)
        return try await (try client.rpc("discard_saved_capture_draft", params: params))
            .execute().value as PropertyStatusSnapshot
    }

    func releaseLocalDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot {
        let params = LocalDraftReleaseRPCPayload(targetPropertyID: propertyID,
            targetSessionID: sessionID, targetDeviceID: deviceID)
        return try await (try client.rpc("release_local_property_status_draft", params: params))
            .execute().value as PropertyStatusSnapshot
    }

    func transition(_ operation: PropertyStatusTransition, propertyID: UUID,
        sessionID: UUID?, deviceID: String, reason: String) async throws -> PropertyStatusSnapshot? {
        let rpc: String
        switch operation {
        case .claim: rpc = "claim_property_status"
        case .heartbeat: rpc = "heartbeat_property_status"
        case .promoteDraft: rpc = "promote_property_status_draft"
        case .promoteLocalDraft: rpc = "promote_local_property_status_draft"
        case .pendingExport: rpc = "set_property_status_pending_export"
        case .exported: rpc = "set_property_status_exported"
        case .release: rpc = "release_property_status_if_owner"
        }
        if operation.requiresSessionID {
            guard let sessionID else { throw PropertyStatusRepositoryError.missingSessionID }
            let params = PropertyStatusSessionRPCPayload(targetPropertyID: propertyID,
                targetSessionID: sessionID, targetDeviceID: deviceID, targetStatusReason: reason)
            if operation == .pendingExport {
                _ = try await (try client.rpc(rpc, params: params)).execute()
                return nil
            }
            return try await (try client.rpc(rpc, params: params))
                .execute().value as PropertyStatusSnapshot
        }
        let params = PropertyStatusDeviceRPCPayload(targetPropertyID: propertyID,
            targetDeviceID: deviceID, targetStatusReason: reason)
        return try await (try client.rpc(rpc, params: params))
            .execute().value as PropertyStatusSnapshot
    }
}
