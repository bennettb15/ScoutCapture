import Foundation

struct ActiveOrganizationMembership: Equatable, Identifiable {
    let id: UUID
    let name: String
    let role: String
    let accessScope: String

    init(id: UUID, name: String, role: String, accessScope: String = "org") {
        self.id = id
        self.name = name
        self.role = role
        self.accessScope = accessScope
    }
}

struct OrganizationAccessMember: Equatable, Identifiable {
    let id: UUID
    let email: String?
    let fullName: String?
    let role: String
    let accessScope: String

    init(
        id: UUID,
        email: String?,
        fullName: String?,
        role: String,
        accessScope: String
    ) {
        self.id = id
        self.email = email
        self.fullName = fullName
        self.role = role
        self.accessScope = accessScope
    }

    var displayName: String {
        if let fullName = OrganizationAccessMember.normalizedText(fullName) {
            return fullName
        }
        if let email = OrganizationAccessMember.normalizedText(email) {
            return email
        }
        return id.uuidString
    }

    private static func normalizedText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct PendingOrganizationInvitation: Equatable, Identifiable {
    let id: UUID
    let orgID: UUID
    let orgName: String
    let inviteeEmail: String
    let role: String
    let createdAt: Date
}

/// Organization membership, invitations, and property access. Callers depend on
/// app concepts, while the adapter owns the remote schema and persistence rules.
protocol OrganizationAccessRepository {
    func organizationExists(id: UUID) async throws -> Bool
    func memberships(for userID: UUID) async throws -> [ActiveOrganizationMembership]
    func pendingInvitations() async throws -> [PendingOrganizationInvitation]
    func members(orgID: UUID) async throws -> [OrganizationAccessMember]
    func invite(email: String, role: String, orgID: UUID) async throws
    func acceptInvitation(id: UUID) async throws -> UUID
    func revokeMembership(userID: UUID, orgID: UUID) async throws
    func propertyGrants(userID: UUID, orgID: UUID) async throws -> Set<UUID>
    func setAccessScope(userID: UUID, orgID: UUID, scope: String, actorID: UUID) async throws
    func grantProperty(userID: UUID, orgID: UUID, propertyID: UUID, actorID: UUID) async throws -> Bool
    func revokeProperty(userID: UUID, orgID: UUID, propertyID: UUID) async throws -> Bool
}

enum PropertyAccessPersistenceError: LocalizedError {
        case missingAuthenticatedUser
        case accessScopeVerificationFailed(expected: String, actual: String?)
        case grantVerificationFailed(propertyID: UUID)
        case revokeVerificationFailed(propertyID: UUID)

        var errorDescription: String? {
            switch self {
            case .missingAuthenticatedUser:
                return "Property access changes require an authenticated user."
            case let .accessScopeVerificationFailed(expected, actual):
                return "Property access scope save failed. Expected '\(expected)', found '\(actual ?? "nil")'."
            case let .grantVerificationFailed(propertyID):
                return "Property access grant save failed for property \(propertyID.uuidString)."
            case let .revokeVerificationFailed(propertyID):
                return "Property access revoke failed for property \(propertyID.uuidString)."
            }
        }
    }

