import Foundation
import Supabase

struct SupabaseSessionUploadIntentRepository: SessionUploadIntentRepository {
    let client: SupabaseClient

    func register(_ intent: SessionUploadIntent) async throws {
        let payload = SupabaseSessionUploadIntentPayload(
            orgID: intent.organizationID.uuidString.lowercased(),
            propertyID: intent.propertyID.uuidString.lowercased(),
            sessionID: intent.sessionID.uuidString.lowercased(),
            sessionType: intent.sessionType.rawValue,
            reportMode: intent.reportMode,
            expectedShotCount: intent.expectedShotCount,
            currentShotIDs: intent.currentShotIDs.map { $0.uuidString.lowercased() }
        )
        _ = try await (try client.rpc("register_session_upload_intent_v2", params: payload)).execute()
    }

    func completedSnapshotID(sessionID: UUID) async throws -> UUID? {
        let rows: [SupabaseSessionUploadIntentCompletionRow] = try await client
            .from("session_upload_intents")
            .select("completed_snapshot_id")
            .eq("session_id", value: sessionID.uuidString.lowercased())
            .limit(1)
            .execute().value
        return rows.first?.completedSnapshotID
    }
}

private struct SupabaseSessionUploadIntentPayload: Encodable {
    let orgID: String
    let propertyID: String
    let sessionID: String
    let sessionType: String
    let reportMode: String
    let expectedShotCount: Int
    let currentShotIDs: [String]

    enum CodingKeys: String, CodingKey {
        case orgID = "p_org_id"
        case propertyID = "p_property_id"
        case sessionID = "p_session_id"
        case sessionType = "p_session_type"
        case reportMode = "p_report_mode"
        case expectedShotCount = "p_expected_shot_count"
        case currentShotIDs = "p_current_shot_ids"
    }
}

private struct SupabaseSessionUploadIntentCompletionRow: Decodable {
    let completedSnapshotID: UUID?

    enum CodingKeys: String, CodingKey {
        case completedSnapshotID = "completed_snapshot_id"
    }
}
