import Foundation
import Supabase

struct SupabaseIssueWriteRepository: IssueWriteRepository {
    let client: SupabaseClient

    func syncDetails(_ change: IssueDetailsChange) async throws -> Bool {
        var activities: [IssueActivityPayload] = []
        if change.previousPriority?.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(change.priority) != .orderedSame {
            activities.append(IssueActivityPayload(
                id: UUID(), orgID: change.organizationID, propertyID: change.propertyID,
                observationID: change.issueID, activityType: "priority_changed",
                fromValue: change.previousPriority, toValue: change.priority,
                createdBy: change.actorID
            ))
        }
        let trade = change.trade ?? ""
        if (change.previousTrade ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(trade) != .orderedSame {
            activities.append(IssueActivityPayload(
                id: UUID(), orgID: change.organizationID, propertyID: change.propertyID,
                observationID: change.issueID, activityType: "trade_changed",
                fromValue: change.previousTrade, toValue: trade.isEmpty ? nil : trade,
                createdBy: change.actorID
            ))
        }
        if !activities.isEmpty {
            try await client.from("punchlist_activity")
                .insert(activities, returning: .minimal)
                .execute()
        }
        let payload = IssueDetailsPayload(
            title: change.reason, detail: change.reason, priority: change.priority,
            trade: trade.isEmpty ? nil : trade,
            updatedAt: Self.timestamp(change.updatedAt), updatedBy: change.actorID
        )
        let rows: [IssueIDRow] = try await client.from("observations")
            .update(payload, returning: .representation)
            .eq("id", value: change.issueID.uuidString.lowercased())
            .eq("org_id", value: change.organizationID.uuidString.lowercased())
            .eq("property_id", value: change.propertyID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute().value
        return rows.count == 1 && rows[0].id == change.issueID
    }

    func addNote(_ note: IssueNoteWrite) async throws -> Bool {
        let table = note.guidedPhoto ? "guided_photo_notes" : "punchlist_activity"
        let targetColumn = note.guidedPhoto ? "shot_id" : "observation_id"
        let existing: [IssueIDRow] = try await client.from(note.guidedPhoto ? "shots" : "observations")
            .select("id")
            .eq("id", value: note.issueID.uuidString.lowercased())
            .eq("org_id", value: note.organizationID.uuidString.lowercased())
            .eq("property_id", value: note.propertyID.uuidString.lowercased())
            .limit(1)
            .execute().value
        guard !existing.isEmpty else { return false }

        let row: [String: String] = [
            "id": note.id.uuidString.lowercased(),
            "org_id": note.organizationID.uuidString.lowercased(),
            "property_id": note.propertyID.uuidString.lowercased(),
            targetColumn: note.issueID.uuidString.lowercased(),
            "activity_type": "note_added",
            "from_value": "scout_capture",
            "note": note.note,
            "created_by": note.createdBy.uuidString.lowercased(),
            "created_at": Self.timestamp(note.createdAt)
        ]
        do {
            try await client.from(table)
                .insert(row, returning: .minimal)
                .execute()
            return true
        } catch {
            // A lost response can follow a successful insert. The stable ID makes retry safe.
            let saved: [SavedIssueNoteRow] = (try? await client.from(table)
                .select("observation_id:\(targetColumn), note, from_value, deleted_at")
                .eq("created_by", value: note.createdBy.uuidString.lowercased())
                .eq("property_id", value: note.propertyID.uuidString.lowercased())
                .eq("id", value: note.id.uuidString.lowercased())
                .limit(1)
                .execute().value) ?? []
            if let saved = saved.first,
               saved.observationID == note.issueID,
               (note.guidedPhoto || saved.note == note.note),
               saved.fromValue == "scout_capture",
               saved.deletedAt == nil {
                return true
            }
            throw error
        }
    }

    func insertObservation(_ row: ObservationReplayRow) async throws {
        try await client.from("observations")
            .insert(ObservationPayload(row), returning: .minimal)
            .execute()
    }

    func updateObservationLineage(_ row: ObservationReplayRow) async throws -> ObservationLineageConfirmation? {
        let rows: [ObservationLineageResult] = try await client.from("observations")
            .update(ObservationLineagePayload(row), returning: .representation)
            .eq("id", value: row.id.uuidString.lowercased())
            .eq("org_id", value: row.orgID.uuidString.lowercased())
            .eq("property_id", value: row.propertyID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute().value
        guard rows.count == 1 else { return nil }
        let saved = rows[0]
        return ObservationLineageConfirmation(
            id: saved.id, orgID: saved.orgID,
            propertyID: saved.propertyID, status: saved.status
        )
    }

    func insertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws {
        try await client.from("observation_updates")
            .insert(ObservationUpdatePayload(row), returning: .minimal)
            .execute()
    }

    func upsertObservation(_ row: ObservationReplayRow) async throws {
        try await client.from("observations")
            .upsert(ObservationPayload(row), onConflict: "id", returning: .minimal)
            .execute()
    }

    func upsertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws {
        try await client.from("observation_updates")
            .upsert(ObservationUpdatePayload(row), onConflict: "id", returning: .minimal)
            .execute()
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

private struct IssueIDRow: Decodable {
    let id: UUID
}

private struct SavedIssueNoteRow: Decodable {
    let observationID: UUID
    let note: String?
    let fromValue: String?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case observationID = "observation_id"
        case note
        case fromValue = "from_value"
        case deletedAt = "deleted_at"
    }
}

private struct IssueDetailsPayload: Encodable {
    let title: String
    let detail: String
    let priority: String
    let trade: String?
    let updatedAt: String
    let updatedBy: UUID

    enum CodingKeys: String, CodingKey {
        case title, detail, priority, trade
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(detail, forKey: .detail)
        try container.encode(priority, forKey: .priority)
        if let trade {
            try container.encode(trade, forKey: .trade)
        } else {
            try container.encodeNil(forKey: .trade)
        }
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(updatedBy, forKey: .updatedBy)
    }
}

private struct IssueActivityPayload: Encodable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let observationID: UUID
    let activityType: String
    let fromValue: String?
    let toValue: String?
    let createdBy: UUID

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case observationID = "observation_id"
        case activityType = "activity_type"
        case fromValue = "from_value"
        case toValue = "to_value"
        case createdBy = "created_by"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(orgID, forKey: .orgID)
        try container.encode(propertyID, forKey: .propertyID)
        try container.encode(observationID, forKey: .observationID)
        try container.encode(activityType, forKey: .activityType)
        try container.encodeIfPresent(fromValue, forKey: .fromValue)
        if let toValue {
            try container.encode(toValue, forKey: .toValue)
        } else {
            try container.encodeNil(forKey: .toValue)
        }
        try container.encode(createdBy, forKey: .createdBy)
    }
}

private struct ObservationPayload: Encodable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID?
    let category: String
    let status: String
    let title: String?
    let detail: String?
    let createdAt: String
    let updatedAt: String
    let updatedBy: UUID?

    init(_ row: ObservationReplayRow) {
        id = row.id
        orgID = row.orgID
        propertyID = row.propertyID
        sessionID = row.sessionID
        shotID = row.shotID
        category = row.category
        status = row.status
        title = row.title
        detail = row.detail
        createdAt = row.createdAt.ISO8601Format()
        updatedAt = row.updatedAt.ISO8601Format()
        updatedBy = row.updatedBy
    }

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case shotID = "shot_id"
        case category, status, title, detail
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
    }
}

private struct ObservationLineagePayload: Encodable {
    let status: String
    let title: String? = nil
    let detail: String? = nil
    let updatedAt: String
    let updatedBy: UUID? = nil
    let priority: String? = nil
    let trade: String? = nil
    let lastUpdateSessionID: UUID
    let lastSeenAt: String?
    let resolvedSessionID: UUID?
    let resolvedAt: String?

    init(_ row: ObservationReplayRow) {
        status = row.status
        updatedAt = row.updatedAt.ISO8601Format()
        lastUpdateSessionID = row.sessionID
        lastSeenAt = row.updatedAt.ISO8601Format()
        resolvedSessionID = row.status == "resolved" ? row.sessionID : nil
        resolvedAt = row.status == "resolved" ? row.updatedAt.ISO8601Format() : nil
    }

    enum CodingKeys: String, CodingKey {
        case status, title, detail
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
        case priority, trade
        case lastUpdateSessionID = "last_update_session_id"
        case lastSeenAt = "last_seen_at"
        case resolvedSessionID = "resolved_session_id"
        case resolvedAt = "resolved_at"
    }
}

private struct ObservationLineageResult: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let status: String?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case status
    }
}

private struct ObservationUpdatePayload: Encodable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let observationID: UUID
    let sessionID: UUID
    let shotID: UUID?
    let updateType: String
    let status: String
    let message: String?
    let note: String?
    let priority: String?
    let trade: String?
    let capturedAt: String?
    let createdAt: String
    let updatedAt: String
    let updatedBy: UUID?

    init(_ row: ObservationUpdateReplayRow) {
        id = row.id
        orgID = row.orgID
        propertyID = row.propertyID
        observationID = row.observationID
        sessionID = row.sessionID
        shotID = row.shotID
        updateType = row.updateType
        status = row.status
        message = row.message
        note = row.note
        priority = row.priority
        trade = row.trade
        capturedAt = row.capturedAt?.ISO8601Format()
        createdAt = row.createdAt.ISO8601Format()
        updatedAt = row.updatedAt.ISO8601Format()
        updatedBy = row.updatedBy
    }

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case observationID = "observation_id"
        case sessionID = "session_id"
        case shotID = "shot_id"
        case updateType = "update_type"
        case status, message, note, priority, trade
        case capturedAt = "captured_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
    }
}
