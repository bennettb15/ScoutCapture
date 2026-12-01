import Foundation
import Supabase

struct SupabaseActivityEventRepository: ActivityEventRepository {
    let client: SupabaseClient

    private static let columns = "id, org_id, session_id, property_id, actor_user_id, event_type, payload, created_at"
    private func value(_ id: UUID) -> String { id.uuidString.lowercased() }

    func organizationEvents(organizationID: UUID, limit: Int) async throws -> [ActivityEventRecord] {
        let rows: [SupabaseActivityEventRow] = try await client.from("session_events")
            .select(Self.columns)
            .eq("org_id", value: value(organizationID))
            .order("created_at", ascending: false)
            .order("id", ascending: false)
            .limit(limit).execute().value
        return try rows.map { try $0.record }
    }

    func propertyEvents(organizationID: UUID, propertyID: UUID, limit: Int) async throws -> [ActivityEventRecord] {
        let rows: [SupabaseActivityEventRow] = try await client.from("session_events")
            .select(Self.columns)
            .eq("org_id", value: value(organizationID))
            .eq("property_id", value: value(propertyID))
            .order("created_at", ascending: false)
            .order("id", ascending: false)
            .limit(limit).execute().value
        return try rows.map { try $0.record }
    }

    func sessionEvents(organizationID: UUID, sessionIDs: [UUID], limit: Int) async throws -> [ActivityEventRecord] {
        guard !sessionIDs.isEmpty else { return [] }
        let rows: [SupabaseActivityEventRow] = try await client.from("session_events")
            .select(Self.columns)
            .eq("org_id", value: value(organizationID))
            .in("session_id", values: sessionIDs.map(value))
            .order("created_at", ascending: false)
            .order("id", ascending: false)
            .limit(limit).execute().value
        return try rows.map { try $0.record }
    }

    func insert(_ event: ActivityEventWrite) async throws {
        let payload = try JSONDecoder().decode([String: AnyJSON].self, from: event.payloadJSON)
        try await client.from("session_events")
            .insert(SupabaseActivityEventInsert(
                orgID: event.organizationID,
                sessionID: event.sessionID,
                propertyID: event.propertyID,
                eventType: event.eventType,
                payload: payload
            ), returning: .minimal)
            .execute()
    }
}

private struct SupabaseActivityEventRow: Decodable {
    let id: UUID
    let orgID: UUID
    let sessionID: UUID?
    let propertyID: UUID?
    let actorUserID: UUID?
    let eventType: String
    let payload: [String: AnyJSON]
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case sessionID = "session_id"
        case propertyID = "property_id"
        case actorUserID = "actor_user_id"
        case eventType = "event_type"
        case payload
        case createdAt = "created_at"
    }

    private static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: trimmed) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: trimmed)
    }

    var record: ActivityEventRecord {
        get throws {
            ActivityEventRecord(
                id: id, organizationID: orgID, sessionID: sessionID,
                propertyID: propertyID, actorUserID: actorUserID,
                eventType: eventType, payloadJSON: try JSONEncoder().encode(payload),
                createdAt: Self.parseDate(createdAt) ?? Date()
            )
        }
    }
}

private struct SupabaseActivityEventInsert: Encodable {
    let orgID: UUID
    let sessionID: UUID?
    let propertyID: UUID?
    let eventType: String
    let payload: [String: AnyJSON]

    enum CodingKeys: String, CodingKey {
        case orgID = "org_id"
        case sessionID = "session_id"
        case propertyID = "property_id"
        case eventType = "event_type"
        case payload
    }
}
