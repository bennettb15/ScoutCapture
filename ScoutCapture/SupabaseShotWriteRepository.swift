import Foundation
import Supabase

struct SupabaseShotWriteRepository: ShotWriteRepository {
    let client: SupabaseClient

    func upsertStorage(_ record: ShotStorageWriteRecord) async throws {
        try await client.from("shots")
            .upsert(record, onConflict: "id", returning: .minimal)
            .execute()
    }

    func writeRich(insert: ShotRichWriteRecord, update: ShotRichWriteRecord, allowInsert: Bool) async throws {
        let record = insert
        if allowInsert {
            var existing: [ShotWriteIDRow] = []
            do {
                existing = try await client.from("shots")
                    .select("id")
                    .eq("id", value: record.id.uuidString.lowercased())
                    .eq("org_id", value: record.orgID.uuidString.lowercased())
                    .eq("session_id", value: record.sessionID.uuidString.lowercased())
                    .limit(1)
                    .execute()
                    .value
            } catch {
                print("[ShotMetadataWrite] event=select_failed_continuing_to_insert shotID=\(record.id.uuidString) sessionID=\(record.sessionID.uuidString) orgID=\(record.orgID.uuidString) error=\(error.localizedDescription)")
            }
            if existing.isEmpty {
                do {
                    try await client.from("shots")
                        .insert(record, returning: .minimal)
                        .execute()
                    return
                } catch {
                    guard (error as? PostgrestError)?.code == "23505" else { throw error }
                    print("[ShotMetadataWrite] event=insert_duplicate_fallback_update shotID=\(record.id.uuidString) sessionID=\(record.sessionID.uuidString) orgID=\(record.orgID.uuidString)")
                }
            }
        }
        try await client.from("shots")
            .update(update, returning: .minimal)
            .eq("id", value: record.id.uuidString.lowercased())
            .eq("org_id", value: record.orgID.uuidString.lowercased())
            .eq("session_id", value: record.sessionID.uuidString.lowercased())
            .execute()
    }

    func reclassifyGuided(
        shotID: UUID,
        linkedShotID: UUID?,
        organizationID: UUID,
        propertyID: UUID,
        fields: ShotReclassificationFields
    ) async throws {
        let rows: [ShotReclassificationRemoteRow] = try await client.from("shots")
            .select("id, session_id, shot_key, logical_shot_identity")
            .eq("id", value: shotID.uuidString.lowercased())
            .eq("org_id", value: organizationID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .limit(1)
            .execute()
            .value
        let linkedRows: [ShotReclassificationRemoteRow]
        if let linkedShotID, linkedShotID != shotID {
            linkedRows = try await client.from("shots")
                .select("id, session_id, shot_key, logical_shot_identity")
                .eq("id", value: linkedShotID.uuidString.lowercased())
                .eq("org_id", value: organizationID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .limit(1)
                .execute()
                .value
        } else {
            linkedRows = []
        }
        // The Guided row ID can remain the original checkpoint after a retake.
        // Its linked shot is the current photo and owns the visible classification.
        guard let source = linkedRows.first ?? rows.first else {
            print("[GuidedReclassification] missing_remote_shot shotID=\(shotID.uuidString)")
            return
        }
        let identity = guidedIdentity(source, fallbackShotKey: fields.shotKey)
        try await updateReclassification(
            shotID: source.id,
            organizationID: organizationID,
            propertyID: propertyID,
            fields: fields,
            identity: identity
        )
        if let predecessor = rows.first,
           predecessor.id != source.id,
           predecessor.sessionID == source.sessionID {
            // A same-session Guided retake leaves its checkpoint ID on the
            // prior photo. Persist the same lineage used by the local draft.
            try await client.from("shots")
                .update(ShotRetakeCurrentPayload(
                    supersedesShotID: predecessor.id,
                    lifecycleUpdatedAt: fields.updatedAt
                ), returning: .minimal)
                .eq("id", value: source.id.uuidString.lowercased())
                .eq("org_id", value: organizationID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .execute()
            try await client.from("shots")
                .update(ShotRetakePredecessorPayload(
                    supersededByShotID: source.id,
                    lifecycleUpdatedAt: fields.updatedAt
                ), returning: .minimal)
                .eq("id", value: predecessor.id.uuidString.lowercased())
                .eq("org_id", value: organizationID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .execute()
        }
        print("[GuidedReclassification] synced shotID=\(source.id.uuidString)")
    }

    func reclassifyFlagged(
        observationID: UUID,
        linkedShotID: UUID?,
        organizationID: UUID,
        propertyID: UUID,
        fields: ShotReclassificationFields
    ) async throws {
        let rows: [ShotReclassificationRemoteRow] = try await client.from("shots")
            .select("id, session_id, shot_key, logical_shot_identity")
            .eq("org_id", value: organizationID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .eq("issue_id", value: observationID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value
        var targets = rows
        if let linkedShotID, rows.first?.id != linkedShotID {
            let linked: [ShotReclassificationRemoteRow] = try await client.from("shots")
                .select("id, session_id, shot_key, logical_shot_identity")
                .eq("id", value: linkedShotID.uuidString.lowercased())
                .eq("org_id", value: organizationID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .eq("issue_id", value: observationID.uuidString.lowercased())
                .limit(1)
                .execute()
                .value
            targets = linked + targets
        }
        guard !targets.isEmpty else {
            print("[FlaggedReclassification] missing_remote_shot issueID=\(observationID.uuidString)")
            return
        }
        for source in targets {
            let originalKey = source.shotKey?.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() ?? fields.shotKey.lowercased()
            let existingIdentity = source.logicalShotIdentity?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let identity = (existingIdentity?.isEmpty == false ? existingIdentity : nil)
                ?? "\(source.sessionID.uuidString.lowercased())|flagged|\(observationID.uuidString.lowercased())|\(originalKey)"
            try await updateReclassification(
                shotID: source.id,
                organizationID: organizationID,
                propertyID: propertyID,
                fields: fields,
                identity: identity
            )
        }
        print("[FlaggedReclassification] synced issueID=\(observationID.uuidString)")
    }

    private func guidedIdentity(_ row: ShotReclassificationRemoteRow, fallbackShotKey: String) -> String {
        let originalKey = row.shotKey?.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? fallbackShotKey.lowercased()
        let existingIdentity = row.logicalShotIdentity?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (existingIdentity?.isEmpty == false ? existingIdentity : nil)
            ?? "\(row.sessionID.uuidString.lowercased())|normal|\(originalKey)"
    }

    private func updateReclassification(
        shotID: UUID,
        organizationID: UUID,
        propertyID: UUID,
        fields: ShotReclassificationFields,
        identity: String
    ) async throws {
        let payload = SupabaseShotReclassificationPayload(fields: fields, logicalShotIdentity: identity)
        try await client.from("shots")
            .update(payload, returning: .minimal)
            .eq("id", value: shotID.uuidString.lowercased())
            .eq("org_id", value: organizationID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .execute()
    }
}

private struct ShotWriteIDRow: Decodable {
    let id: UUID
}

private struct ShotRetakeCurrentPayload: Encodable {
    let supersedesShotID: UUID
    let lifecycleUpdatedAt: String

    enum CodingKeys: String, CodingKey {
        case supersedesShotID = "supersedes_shot_id"
        case lifecycleUpdatedAt = "lifecycle_updated_at"
    }
}

private struct ShotRetakePredecessorPayload: Encodable {
    let lifecycleState = "superseded"
    let supersededByShotID: UUID
    let lifecycleUpdatedAt: String

    enum CodingKeys: String, CodingKey {
        case lifecycleState = "lifecycle_state"
        case supersededByShotID = "superseded_by_shot_id"
        case lifecycleUpdatedAt = "lifecycle_updated_at"
    }
}

private struct ShotReclassificationRemoteRow: Decodable {
    let id: UUID
    let sessionID: UUID
    let shotKey: String?
    let logicalShotIdentity: String?

    enum CodingKeys: String, CodingKey {
        case id
        case sessionID = "session_id"
        case shotKey = "shot_key"
        case logicalShotIdentity = "logical_shot_identity"
    }
}

private struct SupabaseShotReclassificationPayload: Encodable {
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let shotKey: String
    let logicalShotIdentity: String
    let updatedAt: String
    let updatedBy: UUID?

    init(fields: ShotReclassificationFields, logicalShotIdentity: String) {
        building = fields.building
        elevation = fields.elevation
        detailType = fields.detailType
        angleIndex = fields.angleIndex
        shotKey = fields.shotKey
        self.logicalShotIdentity = logicalShotIdentity
        updatedAt = fields.updatedAt
        updatedBy = fields.updatedBy
    }

    enum CodingKeys: String, CodingKey {
        case building, elevation
        case detailType = "detail_type"
        case angleIndex = "angle_index"
        case shotKey = "shot_key"
        case logicalShotIdentity = "logical_shot_identity"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
    }
}
