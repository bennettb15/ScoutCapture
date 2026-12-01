import Foundation
import Supabase

struct SupabaseUserProfileReadRepository: UserProfileReadRepository {
    let client: SupabaseClient

    func profiles(userIDs: [UUID]) async throws -> [UserProfileReadRecord] {
        let ids = Array(Set(userIDs)).map { $0.uuidString.lowercased() }
        guard !ids.isEmpty else { return [] }
        let rows: [SupabaseUserProfileRow] = try await client.from("users_profile")
            .select("id, email, full_name")
            .in("id", values: ids)
            .execute().value
        return rows.map { UserProfileReadRecord(id: $0.id, email: $0.email, fullName: $0.fullName) }
    }
}

private struct SupabaseUserProfileRow: Decodable {
    let id: UUID
    let email: String?
    let fullName: String?

    enum CodingKeys: String, CodingKey {
        case id, email
        case fullName = "full_name"
    }
}
