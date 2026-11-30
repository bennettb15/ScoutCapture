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
        let existing: [IssueIDRow] = try await client.from("observations")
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
            "observation_id": note.issueID.uuidString.lowercased(),
            "activity_type": "note_added",
            "from_value": "scout_capture",
            "note": note.note,
            "created_by": note.createdBy.uuidString.lowercased(),
            "created_at": Self.timestamp(note.createdAt)
        ]
        do {
            try await client.from("punchlist_activity")
                .insert(row, returning: .minimal)
                .execute()
            return true
        } catch {
            // A lost response can follow a successful insert. The stable ID makes retry safe.
            let saved: [SavedIssueNoteRow] = (try? await client.from("punchlist_activity")
                .select("observation_id, note, from_value, deleted_at")
                .eq("id", value: note.id.uuidString.lowercased())
                .limit(1)
                .execute().value) ?? []
            if let saved = saved.first,
               saved.observationID == note.issueID,
               saved.note == note.note,
               saved.fromValue == "scout_capture",
               saved.deletedAt == nil {
                return true
            }
            throw error
        }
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
