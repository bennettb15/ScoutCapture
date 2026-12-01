import Foundation

struct HubCacheBuildRow {
    let property: Property
    let sessions: [Session]
    let visibleDraftCandidates: [Session]
    let pendingDeliveryCandidates: [Session]
}

protocol HubCacheBuilding {
    func build(
        rows: [HubCacheBuildRow],
        organizations: [Organization],
        includeSessionDetails: Bool
    ) -> HubCachePayload

    func meta(for property: Property, organizations: [Organization]) -> HubPropertyMeta
}

struct HubCacheBuilder: HubCacheBuilding {
    func build(
        rows: [HubCacheBuildRow],
        organizations: [Organization],
        includeSessionDetails: Bool
    ) -> HubCachePayload {
        var sessionIndex: [UUID: [Session]] = [:]
        var drafts: [UUID: Session] = [:]
        var pending: [UUID: Session] = [:]
        var metaByProperty: [UUID: HubPropertyMeta] = [:]

        for row in rows {
            let propertyID = row.property.id
            if includeSessionDetails {
                sessionIndex[propertyID] = row.sessions
                drafts[propertyID] = row.visibleDraftCandidates
                    .sorted { $0.startedAt > $1.startedAt }
                    .first
                pending[propertyID] = row.pendingDeliveryCandidates
                    .sorted { $0.startedAt > $1.startedAt }
                    .first
            }
            metaByProperty[propertyID] = meta(
                for: row.property,
                organizations: organizations
            )
        }

        return HubCachePayload(
            sessionIndex: sessionIndex,
            drafts: drafts,
            pending: pending,
            meta: metaByProperty,
            includesSessionDetails: includeSessionDetails
        )
    }

    func meta(for property: Property, organizations: [Organization]) -> HubPropertyMeta {
        let client = property.clientName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let organization = organizations.first(where: { $0.id == property.orgId })?.name
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let address = (property.address ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(
                of: ", United States",
                with: "",
                options: [.caseInsensitive, .anchored, .backwards],
                range: nil
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let name = property.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return HubPropertyMeta(
            clientLine: client.isEmpty ? nil : client,
            addressLine: address.isEmpty ? nil : address,
            normalizedNameToken: name.lowercased(),
            normalizedClientToken: client.lowercased(),
            normalizedOrganizationToken: organization.lowercased(),
            normalizedAddressToken: address.lowercased()
        )
    }
}
