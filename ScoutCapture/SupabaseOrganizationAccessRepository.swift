import Foundation
import Supabase

struct SupabaseOrganizationAccessRepository: OrganizationAccessRepository {
    let client: SupabaseClient

    private static func normalizedAccessScope(_ rawValue: String?) -> String {
        let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value == "property" ? "property" : "org"
    }

    private struct SupabaseAccessibleOrgRecord: Decodable {
        let id: UUID
        let name: String
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabaseOrgMembershipRecord: Decodable {
        let userID: UUID?
        let orgID: UUID
        let role: String
        let accessScope: String?
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case userID = "user_id"
            case orgID = "org_id"
            case role
            case accessScope = "access_scope"
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabaseOrganizationMemberRecord: Decodable {
        let userID: UUID
        let role: String
        let accessScope: String?
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case userID = "user_id"
            case role
            case accessScope = "access_scope"
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabaseMembershipAccessScopeRecord: Decodable {
        let accessScope: String?
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case accessScope = "access_scope"
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabasePropertyAccessGrantRecord: Decodable {
        let propertyID: UUID
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case propertyID = "property_id"
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabasePropertyAccessGrantLookupRecord: Decodable {
        let id: UUID
        let orgID: UUID
        let propertyID: UUID
        let userID: UUID
        let deletedAt: String?
        let createdAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case orgID = "org_id"
            case propertyID = "property_id"
            case userID = "user_id"
            case deletedAt = "deleted_at"
            case createdAt = "created_at"
        }
    }

    private struct SupabasePropertyAccessGrantInsertPayload: Encodable {
        let id: UUID
        let orgID: UUID
        let propertyID: UUID
        let userID: UUID
        let grantedBy: UUID
        let deletedAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case orgID = "org_id"
            case propertyID = "property_id"
            case userID = "user_id"
            case grantedBy = "granted_by"
            case deletedAt = "deleted_at"
        }
    }

    private struct SupabaseMembershipAccessScopeUpdatePayload: Encodable {
        let accessScope: String
        let updatedBy: UUID

        enum CodingKeys: String, CodingKey {
            case accessScope = "access_scope"
            case updatedBy = "updated_by"
        }
    }

    private struct SupabaseUserProfileRecord: Decodable {
        let id: UUID
        let email: String?
        let fullName: String?

        enum CodingKeys: String, CodingKey {
            case id
            case email
            case fullName = "full_name"
        }
    }

    private struct SupabasePendingInvitationRecord: Decodable {
        let id: UUID
        let orgID: UUID
        let orgName: String
        let inviteeEmail: String
        let role: String
        let createdAt: Date

        enum CodingKeys: String, CodingKey {
            case id
            case orgID = "org_id"
            case orgName = "org_name"
            case inviteeEmail = "invitee_email"
            case role
            case createdAt = "created_at"
        }
    }

    private struct CreateOrgInvitationRPCPayload: Encodable {
        let targetOrgID: UUID
        let targetInviteeEmail: String
        let targetRole: String

        enum CodingKeys: String, CodingKey {
            case targetOrgID = "target_org_id"
            case targetInviteeEmail = "target_invitee_email"
            case targetRole = "target_role"
        }
    }

    private struct AcceptOrgInvitationRPCPayload: Encodable {
        let targetInvitationID: UUID

        enum CodingKeys: String, CodingKey {
            case targetInvitationID = "target_invitation_id"
        }
    }

    private struct RevokeOrgAccessRPCPayload: Encodable {
        let targetOrgID: UUID
        let targetUserID: UUID?
        let targetInvitationID: UUID?

        enum CodingKeys: String, CodingKey {
            case targetOrgID = "target_org_id"
            case targetUserID = "target_user_id"
            case targetInvitationID = "target_invitation_id"
        }
    }

    private struct SupabaseOrgIdentityRecord: Decodable { let id: UUID }

    func organizationExists(id: UUID) async throws -> Bool {
        let rows = try await client.from("orgs")
            .select("id")
            .eq("id", value: id.uuidString.lowercased())
            .limit(1)
            .execute().value as [SupabaseOrgIdentityRecord]
        return rows.first?.id == id
    }

    func memberships(for userID: UUID) async throws -> [ActiveOrganizationMembership] {
        let membershipRows = try await client.from("org_memberships")
            .select("user_id, org_id, role, access_scope, deleted_at")
            .execute().value as [SupabaseOrgMembershipRecord]
        let orgRows = try await client.from("orgs")
            .select("id, name, deleted_at")
            .execute().value as [SupabaseAccessibleOrgRecord]
        let namesByID = Dictionary(uniqueKeysWithValues: orgRows
            .filter { $0.deletedAt == nil }.map { ($0.id, $0.name) })
        return membershipRows.filter { $0.deletedAt == nil && $0.userID == userID }
            .compactMap { row in
                namesByID[row.orgID].map {
                    ActiveOrganizationMembership(id: row.orgID, name: $0, role: row.role,
                        accessScope: Self.normalizedAccessScope(row.accessScope))
                }
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func pendingInvitations() async throws -> [PendingOrganizationInvitation] {
        let rows = try await (try client.rpc("list_pending_org_invitations"))
            .execute().value as [SupabasePendingInvitationRecord]
        return rows.map { PendingOrganizationInvitation(id: $0.id, orgID: $0.orgID,
            orgName: $0.orgName, inviteeEmail: $0.inviteeEmail, role: $0.role,
            createdAt: $0.createdAt) }
            .sorted { $0.createdAt == $1.createdAt
                ? $0.orgName.localizedCaseInsensitiveCompare($1.orgName) == .orderedAscending
                : $0.createdAt > $1.createdAt }
    }

    func members(orgID: UUID) async throws -> [OrganizationAccessMember] {
        let membershipRows = try await client.from("org_memberships")
            .select("user_id, role, access_scope, deleted_at")
            .eq("org_id", value: orgID.uuidString.lowercased())
            .execute().value as [SupabaseOrganizationMemberRecord]
        let userRows = try await client.from("users_profile")
            .select("id, email, full_name")
            .execute().value as [SupabaseUserProfileRecord]
        let profilesByID = Dictionary(uniqueKeysWithValues: userRows.map { ($0.id, $0) })
        return membershipRows.filter { $0.deletedAt == nil }.map { row in
            let profile = profilesByID[row.userID]
            return OrganizationAccessMember(id: row.userID, email: profile?.email,
                fullName: profile?.fullName, role: row.role,
                accessScope: Self.normalizedAccessScope(row.accessScope))
        }
    }

    func invite(email: String, role: String, orgID: UUID) async throws {
        let params = CreateOrgInvitationRPCPayload(targetOrgID: orgID,
            targetInviteeEmail: email, targetRole: role)
        _ = try await (try client.rpc("create_org_invitation", params: params)).execute()
    }

    func acceptInvitation(id: UUID) async throws -> UUID {
        let params = AcceptOrgInvitationRPCPayload(targetInvitationID: id)
        return try await (try client.rpc("accept_org_invitation", params: params))
            .execute().value as UUID
    }

    func revokeMembership(userID: UUID, orgID: UUID) async throws {
        let params = RevokeOrgAccessRPCPayload(targetOrgID: orgID,
            targetUserID: userID, targetInvitationID: nil)
        _ = try await (try client.rpc("revoke_org_access", params: params)).execute()
    }

    func propertyGrants(userID: UUID, orgID: UUID) async throws -> Set<UUID> {
        let rows = try await client.from("property_access_grants")
            .select("property_id, deleted_at")
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("user_id", value: userID.uuidString.lowercased())
            .execute().value as [SupabasePropertyAccessGrantRecord]
        return Set(rows.filter { $0.deletedAt == nil }.map(\.propertyID))
    }

    func setAccessScope(userID: UUID, orgID: UUID, scope: String, actorID: UUID) async throws {
        let normalizedScope = Self.normalizedAccessScope(scope)
        let payload = SupabaseMembershipAccessScopeUpdatePayload(
            accessScope: normalizedScope,
            updatedBy: actorID
        )

        do {
            try await client
                .from("org_memberships")
                .update(payload, returning: .minimal)
                .eq("org_id", value: orgID.uuidString.lowercased())
                .eq("user_id", value: userID.uuidString.lowercased())
                .is("deleted_at", value: nil)
                .execute()
        } catch {
            print(
                "[PropertyAccessSave] phase=set_scope_update_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "expectedScope=\(normalizedScope) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        let verificationRows: [SupabaseMembershipAccessScopeRecord]
        do {
            verificationRows = try await client
                .from("org_memberships")
                .select("access_scope, deleted_at")
                .eq("org_id", value: orgID.uuidString.lowercased())
                .eq("user_id", value: userID.uuidString.lowercased())
                .is("deleted_at", value: nil)
                .execute()
                .value as [SupabaseMembershipAccessScopeRecord]
        } catch {
            print(
                "[PropertyAccessSave] phase=set_scope_verify_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "expectedScope=\(normalizedScope) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        let persistedScope = verificationRows.first.flatMap(\.accessScope).map(Self.normalizedAccessScope)
        guard persistedScope == normalizedScope else {
            print(
                "[PropertyAccessSave] phase=set_scope_verify_failed " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "expectedScope=\(normalizedScope) " +
                "actualScope=\(persistedScope ?? "nil")"
            )
            throw PropertyAccessPersistenceError.accessScopeVerificationFailed(
                expected: normalizedScope,
                actual: persistedScope
            )
        }

    }

    func grantProperty(userID: UUID, orgID: UUID, propertyID: UUID, actorID: UUID) async throws -> Bool {
        let existingRows: [SupabasePropertyAccessGrantLookupRecord]
        do {
            existingRows = try await client
                .from("property_access_grants")
                .select("id, org_id, property_id, user_id, deleted_at, created_at")
                .eq("org_id", value: orgID.uuidString.lowercased())
                .eq("user_id", value: userID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .execute()
                .value as [SupabasePropertyAccessGrantLookupRecord]
        } catch {
            print(
                "[PropertyAccessSave] phase=grant_lookup_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        let activeExistingRow = existingRows.first(where: { $0.deletedAt == nil })
        let deletedExistingRows = existingRows.filter { $0.deletedAt != nil }

        if activeExistingRow != nil {
            return false
        }

        _ = deletedExistingRows.max(by: { ($0.createdAt ?? "") < ($1.createdAt ?? "") })

        let newGrantID = UUID()
        let payload = SupabasePropertyAccessGrantInsertPayload(
            id: newGrantID,
            orgID: orgID,
            propertyID: propertyID,
            userID: userID,
            grantedBy: actorID,
            deletedAt: nil
        )
        do {
            try await client
                .from("property_access_grants")
                .insert(payload, returning: .minimal)
                .execute()
        } catch {
            print(
                "[PropertyAccessSave] phase=grant_insert_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString) " +
                "newGrantID=\(newGrantID.uuidString) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        do {
            _ = try await client
                .from("property_access_grants")
                .select("id, org_id, property_id, user_id, deleted_at, created_at")
                .eq("id", value: newGrantID.uuidString.lowercased())
                .execute()
                .value as [SupabasePropertyAccessGrantLookupRecord]
        } catch {
            print(
                "[PropertyAccessSave] phase=grant_insert_verify_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString) " +
                "newGrantID=\(newGrantID.uuidString) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        let verificationRows: [SupabasePropertyAccessGrantRecord]
        do {
            verificationRows = try await client
                .from("property_access_grants")
                .select("property_id, deleted_at")
                .eq("org_id", value: orgID.uuidString.lowercased())
                .eq("user_id", value: userID.uuidString.lowercased())
                .eq("property_id", value: propertyID.uuidString.lowercased())
                .execute()
                .value as [SupabasePropertyAccessGrantRecord]
        } catch {
            print(
                "[PropertyAccessSave] phase=grant_verify_error " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString) " +
                "error=\(error.localizedDescription)"
            )
            throw error
        }

        let hasActiveGrant = verificationRows.contains { $0.propertyID == propertyID && $0.deletedAt == nil }

        guard hasActiveGrant else {
            print(
                "[PropertyAccessSave] phase=grant_verify_failed " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString)"
            )
            throw PropertyAccessPersistenceError.grantVerificationFailed(propertyID: propertyID)
        }
        return true


    }

    func revokeProperty(userID: UUID, orgID: UUID, propertyID: UUID) async throws -> Bool {
        let existingRows = try await client
            .from("property_access_grants")
            .select("property_id, deleted_at")
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("user_id", value: userID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .execute()
            .value as [SupabasePropertyAccessGrantRecord]

        let hadActiveGrant = existingRows.contains { $0.propertyID == propertyID && $0.deletedAt == nil }
        guard hadActiveGrant else { return false }

        let payload = ["deleted_at": Date().ISO8601Format()]
        try await client
            .from("property_access_grants")
            .update(payload, returning: .minimal)
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("user_id", value: userID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute()

        let verificationRows = try await client
            .from("property_access_grants")
            .select("property_id, deleted_at")
            .eq("org_id", value: orgID.uuidString.lowercased())
            .eq("user_id", value: userID.uuidString.lowercased())
            .eq("property_id", value: propertyID.uuidString.lowercased())
            .execute()
            .value as [SupabasePropertyAccessGrantRecord]

        let hasActiveGrant = verificationRows.contains { $0.propertyID == propertyID && $0.deletedAt == nil }
        guard !hasActiveGrant else {
            print(
                "[PropertyAccessSave] phase=revoke_verify_failed " +
                "targetUserID=\(userID.uuidString) " +
                "orgID=\(orgID.uuidString) " +
                "propertyID=\(propertyID.uuidString)"
            )
            throw PropertyAccessPersistenceError.revokeVerificationFailed(propertyID: propertyID)
        }
        return true


    }
}
