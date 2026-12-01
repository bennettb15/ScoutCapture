import Foundation

struct UserProfileReadRecord {
    let id: UUID
    let email: String?
    let fullName: String?
}

protocol UserProfileReadRepository {
    func profiles(userIDs: [UUID]) async throws -> [UserProfileReadRecord]
}
