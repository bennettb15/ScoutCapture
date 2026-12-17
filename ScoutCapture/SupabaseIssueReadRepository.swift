import Foundation
import Supabase

struct SupabaseIssueReadRepository: IssueReadRepository {
    let client: SupabaseClient

    private func value(_ id: UUID) -> String { id.uuidString.lowercased() }
    private func values(_ ids: [UUID]) -> [String] {
        Array(Set(ids)).map(value).sorted()
    }

    private static let observationColumns = "id, org_id, property_id, session_id, status, updated_at, deleted_at"
    private static let updateColumns = "id, org_id, property_id, observation_id, session_id, shot_id, update_type, status, updated_at, deleted_at"

    func remoteOnlyObservations(organizationID: UUID) async throws -> [RemoteOnlySessionDetailObservationRecord] {
        try await client.from("observations")
            .select(Self.observationColumns)
            .eq("org_id", value: value(organizationID))
            .limit(5_000).execute().value
    }

    func canonicalObservations(organizationID: UUID, sessionID: UUID) async throws -> [CanonicalReadRemoteObservationRecord] {
        try await client.from("observations")
            .select(Self.observationColumns)
            .eq("org_id", value: value(organizationID))
            .eq("session_id", value: value(sessionID))
            .limit(5_000).execute().value
    }

    func observations(ids: [UUID], organizationID: UUID?) async throws -> [CanonicalReadRemoteObservationRecord] {
        let ids = values(ids)
        guard !ids.isEmpty else { return [] }
        var query = client.from("observations")
            .select(Self.observationColumns)
            .in("id", values: ids)
        if let organizationID { query = query.eq("org_id", value: value(organizationID)) }
        return try await query.limit(ids.count).execute().value
    }

    func canonicalObservationUpdates(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteObservationUpdateReplayRecord] {
        try await client.from("observation_updates")
            .select(Self.updateColumns)
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .eq("session_id", value: value(sessionID))
            .is("deleted_at", value: nil)
            .limit(5_000).execute().value
    }

    func observationUpdates(ids: [UUID]) async throws -> [RemoteObservationUpdateReplayRecord] {
        let ids = values(ids)
        guard !ids.isEmpty else { return [] }
        return try await client.from("observation_updates")
            .select(Self.updateColumns)
            .in("id", values: ids)
            .limit(ids.count).execute().value
    }

    func naturalObservationUpdates(sessionIDs: [UUID], observationIDs: [UUID], updateTypes: [String]) async throws -> [RemoteObservationUpdateReplayRecord] {
        let sessionIDs = values(sessionIDs)
        let observationIDs = values(observationIDs)
        let updateTypes = Array(Set(updateTypes)).sorted()
        guard !sessionIDs.isEmpty, !observationIDs.isEmpty, !updateTypes.isEmpty else { return [] }
        return try await client.from("observation_updates")
            .select(Self.updateColumns)
            .in("session_id", values: sessionIDs)
            .in("observation_id", values: observationIDs)
            .in("update_type", values: updateTypes)
            .is("deleted_at", value: nil)
            .limit(5_000).execute().value
    }

    func overlayObservations(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistObservationRecord] {
        try await client.from("observations")
            .select("id, property_id, session_id, shot_id, title, detail, status, priority, trade, updated_at, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .limit(5_000).execute().value
    }

    func overlayUpdates(organizationID: UUID, propertyID: UUID) async throws -> [RemoteObservationUpdateReplayRecord] {
        try await client.from("observation_updates")
            .select("id, org_id, property_id, observation_id, session_id, shot_id, update_type, status, priority, trade, updated_at, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .order("updated_at", ascending: false)
            .limit(5_000).execute().value
    }

    func overlayActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] {
        try await client.from("punchlist_activity")
            .select("id, property_id, observation_id, shot_id, activity_type, from_value, to_value, created_at, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .in("activity_type", values: [
                "priority_changed", "trade_changed", "status_changed",
                "completion_submitted", "completion_approved", "completion_rejected",
                FieldResolutionOutcome.activityType
            ])
            .order("created_at", ascending: false)
            .limit(5_000).execute().value
    }

    func guidedNotes(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] {
        var result = [RemotePortalPunchlistActivityRecord]()
        while true {
            let batch: [RemotePortalPunchlistActivityRecord] = try await client.from("guided_photo_notes")
                .select("id,org_id,property_id,shot_id,note,created_by,created_at,from_value")
                .eq("org_id", value: value(organizationID))
                .eq("property_id", value: value(propertyID))
                .order("id").range(from: result.count, to: result.count + 499)
                .execute().value
            result += batch
            if batch.count < 500 { return result }
        }
    }

    func noteActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord] {
        try await client.from("punchlist_activity")
            .select("id, org_id, property_id, observation_id, shot_id, activity_type, from_value, to_value, note, created_by, created_at, deleted_at")
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .is("deleted_at", value: nil)
            .in("activity_type", values: ["note_added", "completion_submitted", "completion_approved"])
            .order("created_at", ascending: false)
            .limit(5_000).execute().value
    }
}
