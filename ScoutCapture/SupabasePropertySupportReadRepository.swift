import Foundation
import Supabase

private struct SupabaseRowUpdatedAtRecord: Decodable {
    let id: UUID
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case updatedAt = "updated_at"
    }
}

struct SupabasePropertySupportReadRepository: PropertySupportReadRepository {
    let client: SupabaseClient

    private func value(_ id: UUID) -> String { id.uuidString.lowercased() }
    private static let deltaColumns = "id, org_id, folder_id, capture_profile, client_name, client_email, client_phone, name, address_line1, city, state, postal_code, baseline_session_id, is_archived, created_at, updated_at, updated_by, revision, deleted_at"

    func deltas(organizationID: UUID, updatedAfter: Date?) async throws -> [RemotePropertyDeltaRecord] {
        var query = client.from("properties").select(Self.deltaColumns)
            .eq("org_id", value: value(organizationID))
        if let updatedAfter { query = query.gt("updated_at", value: Self.timestamp(updatedAfter)) }
        return try await query.order("updated_at", ascending: true).limit(500).execute().value
    }

    func shadowTimestamp(propertyID: UUID, organizationID: UUID) async throws -> Date? {
        let rows: [SupabaseRowUpdatedAtRecord] = try await client.from("properties")
            .select("id, updated_at")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return rows.first?.updatedAt
    }

    func divergence(organizationID: UUID) async throws -> [DivergenceRemotePropertyRecord] {
        try await client.from("properties")
            .select("id, org_id, capture_profile, is_archived, deleted_at")
            .eq("org_id", value: value(organizationID))
            .limit(1_000).execute().value
    }

    func canonical(organizationID: UUID, propertyID: UUID) async throws -> [CanonicalReadRemotePropertyRecord] {
        try await client.from("properties")
            .select("id, org_id, updated_at, revision, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("id", value: value(propertyID))
            .limit(2).execute().value
    }

    func activeParent(propertyID: UUID) async throws -> SessionSnapshotRemotePropertyPreflightRow? {
        let rows: [SessionSnapshotRemotePropertyPreflightRow] = try await client.from("properties")
            .select("id, org_id, is_archived")
            .eq("id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .eq("is_archived", value: false)
            .limit(1).execute().value
        return rows.first
    }

    func exists(propertyID: UUID, organizationID: UUID) async throws -> Bool {
        let rows: [PropertyReadIDRow] = try await client.from("properties")
            .select("id")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return !rows.isEmpty
    }

    func identities(organizationID: UUID) async throws -> [RemotePropertyIdentityRecord] {
        try await client.from("properties")
            .select("id, org_id, name")
            .eq("org_id", value: value(organizationID))
            .execute().value
    }

    func identity(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyIdentityRecord? {
        let rows: [RemotePropertyIdentityRecord] = try await client.from("properties")
            .select("id, org_id, name")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return rows.first
    }

    func freshness(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyFreshnessRecord? {
        let rows: [RemotePropertyFreshnessRecord] = try await client.from("properties")
            .select("id, org_id, updated_at, revision, deleted_at, is_archived, capture_profile")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return rows.first
    }

    func delta(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyDeltaRecord? {
        let rows: [RemotePropertyDeltaRecord] = try await client.from("properties")
            .select(Self.deltaColumns)
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return rows.first
    }

    func propertyIDs(organizationID: UUID) async throws -> Set<UUID> {
        let rows: [PropertyReadIDRow] = try await client.from("properties")
            .select("id")
            .eq("org_id", value: value(organizationID))
            .execute().value
        return Set(rows.map(\.id))
    }

    func captureProfile(propertyID: UUID, organizationID: UUID) async throws -> PropertyCaptureProfileReadRecord? {
        let rows: [PropertyCaptureProfileReadRecord] = try await client.from("properties")
            .select("id, org_id, capture_profile")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .limit(1).execute().value
        return rows.first
    }

    func baselineSessionID(propertyID: UUID, organizationID: UUID) async throws -> UUID? {
        let rows: [PropertyBaselineReadRow] = try await client.from("properties")
            .select("baseline_session_id")
            .eq("id", value: value(propertyID))
            .eq("org_id", value: value(organizationID))
            .is("deleted_at", value: nil)
            .limit(1).execute().value
        guard let property = rows.first else { return nil }
        if let baselineSessionID = property.baselineSessionID {
            return baselineSessionID
        }

        // Older completed Full Documentation sessions can have a verified
        // snapshot even when the property never received a baseline pointer.
        // Check both manifest key spellings used by existing snapshots.
        for sessionTypeKey in ["sessionType", "session_type"] {
            let snapshots: [PropertyBaselineSnapshotReadRow] = try await client.from("session_snapshots")
                .select("session_id")
                .eq("org_id", value: value(organizationID))
                .eq("property_id", value: value(propertyID))
                .eq("snapshot_kind", value: "completed")
                .eq("session_status", value: "completed")
                .eq("is_sealed", value: true)
                .eq("manifest->>\(sessionTypeKey)", value: "full_documentation")
                .is("deleted_at", value: nil)
                .is("superseded_at", value: nil)
                .limit(1).execute().value
            if let sessionID = snapshots.first?.sessionID {
                return sessionID
            }
        }
        return nil
    }

    func recentlyDeleted(organizationID: UUID) async throws -> [RecentlyDeletedPropertyRecord] {
        try await (try client.rpc("fetch_recently_deleted_properties", params: PropertyRecentlyDeletedParams(targetOrgID: organizationID)))
            .execute().value
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

private struct PropertyReadIDRow: Decodable { let id: UUID }

private struct PropertyBaselineReadRow: Decodable {
    let baselineSessionID: UUID?
    enum CodingKeys: String, CodingKey { case baselineSessionID = "baseline_session_id" }
}

private struct PropertyBaselineSnapshotReadRow: Decodable {
    let sessionID: UUID
    enum CodingKeys: String, CodingKey { case sessionID = "session_id" }
}

private struct PropertyRecentlyDeletedParams: Encodable {
    let targetOrgID: UUID
    enum CodingKeys: String, CodingKey { case targetOrgID = "target_org_id" }
}
