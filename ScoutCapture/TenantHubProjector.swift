import Foundation

struct TenantHubAccessScope {
    let requiresAuthentication: Bool
    let organizationID: UUID?
    let propertyScoped: Bool
    let authorizedPropertyIDs: Set<UUID>
}

struct TenantHubProjection {
    let organizations: [Organization]
    let properties: [Property]
    let sessionIndex: [UUID: [Session]]
    let drafts: [UUID: Session]
    let pending: [UUID: Session]
    let meta: [UUID: HubPropertyMeta]
    let propertyIDs: Set<UUID>
    let sessionIDs: Set<UUID>
}

protocol TenantHubProjecting {
    func visibleProperties(
        from properties: [Property],
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> [Property]

    func archivedProperties(
        from properties: [Property],
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> [Property]

    func recentlyDeletedProperties(
        from properties: [Property],
        access: TenantHubAccessScope
    ) -> [Property]

    func project(
        backing: HubBackingState,
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> TenantHubProjection
}

struct TenantHubProjector: TenantHubProjecting {
    func visibleProperties(
        from properties: [Property],
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> [Property] {
        let uniqueProperties = canonicalizer.canonicalize(properties)
        guard access.requiresAuthentication else {
            return uniqueProperties.filter { $0.deletedAt == nil }
        }
        guard let organizationID = access.organizationID else { return [] }
        let orgScoped = uniqueProperties.filter {
            $0.orgId == organizationID && $0.deletedAt == nil
        }
        guard access.propertyScoped else { return orgScoped }
        return orgScoped.filter { access.authorizedPropertyIDs.contains($0.id) }
    }

    func archivedProperties(
        from properties: [Property],
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> [Property] {
        visibleProperties(
            from: properties, access: access, canonicalizer: canonicalizer
        ).filter { $0.isArchived }
    }

    func recentlyDeletedProperties(
        from properties: [Property],
        access: TenantHubAccessScope
    ) -> [Property] {
        guard access.requiresAuthentication else {
            return properties.filter { $0.deletedAt != nil }
        }
        guard let organizationID = access.organizationID else { return [] }
        let orgScoped = properties.filter {
            $0.orgId == organizationID && $0.deletedAt != nil
        }
        guard access.propertyScoped else { return orgScoped }
        return orgScoped.filter { access.authorizedPropertyIDs.contains($0.id) }
    }

    func project(
        backing: HubBackingState,
        access: TenantHubAccessScope,
        canonicalizer: any PropertyCanonicalizing
    ) -> TenantHubProjection {
        let organizations: [Organization]
        if access.requiresAuthentication {
            organizations = access.organizationID.map { organizationID in
                backing.organizations.filter { $0.id == organizationID }
            } ?? []
        } else {
            organizations = backing.organizations
        }
        let properties = visibleProperties(
            from: backing.properties,
            access: access,
            canonicalizer: canonicalizer
        )
        let propertyIDs = Set(properties.map(\.id))
        let sessionIndex = backing.sessionIndex
            .filter { propertyIDs.contains($0.key) }
            .mapValues { sessions in
                var uniqueByID: [UUID: Session] = [:]
                for session in sessions {
                    uniqueByID[session.id] = session
                }
                return uniqueByID.values.filter { $0.deletedAt == nil }
            }
        let drafts = backing.drafts.filter {
            propertyIDs.contains($0.key) && $0.value.deletedAt == nil
        }
        let pending = backing.pending.filter {
            propertyIDs.contains($0.key) && $0.value.deletedAt == nil
        }
        let meta = backing.meta.filter { propertyIDs.contains($0.key) }
        let sessionIDs = Set(sessionIndex.values.flatMap { $0.map(\.id) })
        return TenantHubProjection(
            organizations: organizations,
            properties: properties,
            sessionIndex: sessionIndex,
            drafts: drafts,
            pending: pending,
            meta: meta,
            propertyIDs: propertyIDs,
            sessionIDs: sessionIDs
        )
    }
}
