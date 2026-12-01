import Foundation
import Supabase

struct SupabaseFieldResolutionPolicyRepository: FieldResolutionPolicyRepository {
    let client: SupabaseClient

    func requiresReview(organizationID: UUID) async throws -> Bool? {
        do {
            let rows: [FieldResolutionPolicyRow] = try await client.from("orgs")
                .select("require_review_for_field_resolutions")
                .eq("id", value: organizationID.uuidString.lowercased())
                .is("deleted_at", value: nil)
                .limit(1)
                .execute().value
            return rows.first?.requiresReview
        } catch let error as PostgrestError where error.code == "42703" || error.code == "PGRST204" {
            // Older servers without this setting retain the existing review workflow.
            return nil
        }
    }
}

private struct FieldResolutionPolicyRow: Decodable {
    let requiresReview: Bool?

    enum CodingKeys: String, CodingKey {
        case requiresReview = "require_review_for_field_resolutions"
    }
}
