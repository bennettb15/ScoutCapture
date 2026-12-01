import Foundation

struct OrganizationAccessDecision {
    let membership: ActiveOrganizationMembership?
    let isOwner: Bool
    let canRecoverDeletedProperties: Bool
    let isPropertyScoped: Bool
}

protocol OrganizationAccessProjecting {
    func decision(
        for organizationID: UUID?,
        memberships: [ActiveOrganizationMembership]
    ) -> OrganizationAccessDecision

    func selectionOptions(
        requiresAuthentication: Bool,
        memberships: [ActiveOrganizationMembership],
        localOrganizations: [Organization],
        visibleOrganizations: [Organization]
    ) -> [Organization]

    func deduplicated(_ organizations: [Organization]) -> [Organization]
    func normalizedAccessScope(_ rawValue: String?) -> String
    func roleSortIndex(_ role: String) -> Int
}

struct OrganizationAccessProjector: OrganizationAccessProjecting {
    func decision(
        for organizationID: UUID?,
        memberships: [ActiveOrganizationMembership]
    ) -> OrganizationAccessDecision {
        let membership = organizationID.flatMap { id in
            memberships.first { $0.id == id }
        }
        let role = membership?.role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return OrganizationAccessDecision(
            membership: membership,
            isOwner: role == "owner",
            canRecoverDeletedProperties: role == "owner" || role == "manager",
            isPropertyScoped: normalizedAccessScope(membership?.accessScope) == "property"
        )
    }

    func selectionOptions(
        requiresAuthentication: Bool,
        memberships: [ActiveOrganizationMembership],
        localOrganizations: [Organization],
        visibleOrganizations: [Organization]
    ) -> [Organization] {
        let candidates: [Organization]
        if requiresAuthentication {
            candidates = memberships.map { membership in
                let localMatch = localOrganizations.first { $0.id == membership.id }
                return Organization(
                    id: membership.id,
                    name: membership.name,
                    contacts: localMatch?.contacts ?? []
                )
            }
        } else {
            candidates = visibleOrganizations
        }
        return deduplicated(candidates)
    }

    func deduplicated(_ organizations: [Organization]) -> [Organization] {
        var seen = Set<UUID>()
        return organizations.filter { seen.insert($0.id).inserted }
    }

    func normalizedAccessScope(_ rawValue: String?) -> String {
        let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed == "property" ? "property" : "org"
    }

    func roleSortIndex(_ role: String) -> Int {
        switch role.lowercased() {
        case "owner": return 0
        case "manager": return 1
        case "field": return 2
        case "viewer": return 3
        default: return 99
        }
    }
}
