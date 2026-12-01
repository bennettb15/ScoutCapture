import Foundation

protocol FieldResolutionPolicyRepository {
    /// Nil means the organization has no server policy; the app uses its default.
    func requiresReview(organizationID: UUID) async throws -> Bool?
}
