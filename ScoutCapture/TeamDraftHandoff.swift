import Foundation
import Supabase

/// A successful online exit records the full local inventory. Only the matching
/// immutable checkpoint can make that inventory available to another writer.
protocol DraftHandoffPublishing {
    func registerExit(_ draft: FastRuntimeSavedDraftSummary, device: String) async throws -> Bool
    func confirmExit(_ key: DraftIdentity, device: String, snapshot: UUID) async throws -> Bool
}

extension SupabaseDraftCheckpointRepository: DraftHandoffPublishing {
    private struct Exit: Encodable {
        let pid: UUID
        let sid: UUID
        let device: String
        let photo_ids: [UUID]
    }

    private struct Confirmation: Encodable {
        let pid: UUID
        let sid: UUID
        let device: String
        let snap: UUID
    }

    func registerExit(_ draft: FastRuntimeSavedDraftSummary, device: String) async throws -> Bool {
        guard draft.photoCount > 0, draft.ownerDeviceID == device else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = try decoder.decode([FastRuntimeShotRecord].self,
            from: Data(contentsOf: URL(fileURLWithPath: draft.metadataPath)))
        let ids = records.map(\.id)
        guard records.count == draft.photoCount, Set(ids).count == draft.photoCount,
              records.allSatisfy({ $0.propertyID == draft.propertyID && $0.sessionID == draft.sessionID })
        else { return false }
        return try await client.rpc("register_draft_exit", params: Exit(
            pid: draft.propertyID, sid: draft.sessionID, device: device, photo_ids: ids
        )).execute().value
    }

    func confirmExit(_ key: DraftIdentity, device: String, snapshot: UUID) async throws -> Bool {
        try await client.rpc("confirm_draft_exit", params: Confirmation(
            pid: key.propertyID, sid: key.sessionID, device: device, snap: snapshot
        )).execute().value
    }
}
