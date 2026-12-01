import Foundation

struct HubPropertyMeta: Equatable {
    let clientLine: String?
    let addressLine: String?
    let normalizedNameToken: String
    let normalizedClientToken: String
    let normalizedOrganizationToken: String
    let normalizedAddressToken: String
}

struct HubCachePayload {
    let sessionIndex: [UUID: [Session]]
    let drafts: [UUID: Session]
    let pending: [UUID: Session]
    let meta: [UUID: HubPropertyMeta]
    let includesSessionDetails: Bool
}

protocol HubCacheReconciling {
    func merge(
        replacingOrganizationID: UUID,
        currentProperties: [Property],
        mergedProperties: [Property],
        currentCaches: HubCachePayload,
        remoteCaches: HubCachePayload
    ) -> HubCachePayload

    func normalize(_ caches: HubCachePayload) -> HubCachePayload
}

struct HubCacheReconciler: HubCacheReconciling {
    func merge(
        replacingOrganizationID organizationID: UUID,
        currentProperties: [Property],
        mergedProperties: [Property],
        currentCaches: HubCachePayload,
        remoteCaches: HubCachePayload
    ) -> HubCachePayload {
        let currentPropertyIDs = Set(
            currentProperties.filter { $0.orgId == organizationID }.map(\.id)
        )
        let mergedPropertyIDs = Set(
            mergedProperties.filter { $0.orgId == organizationID }.map(\.id)
        )
        let replacedPropertyIDs = currentPropertyIDs.union(mergedPropertyIDs)

        let sessionIndex = currentCaches.sessionIndex
            .filter { !replacedPropertyIDs.contains($0.key) }
            .merging(remoteCaches.sessionIndex) { _, new in new }
        let drafts = currentCaches.drafts
            .filter { !replacedPropertyIDs.contains($0.key) }
            .merging(remoteCaches.drafts) { _, new in new }
        let pending = currentCaches.pending
            .filter { !replacedPropertyIDs.contains($0.key) }
            .merging(remoteCaches.pending) { _, new in new }
        let meta = currentCaches.meta
            .filter { !replacedPropertyIDs.contains($0.key) }
            .merging(remoteCaches.meta) { _, new in new }

        return HubCachePayload(
            sessionIndex: sessionIndex,
            drafts: drafts,
            pending: pending,
            meta: meta,
            includesSessionDetails: remoteCaches.includesSessionDetails
        )
    }

    func normalize(_ caches: HubCachePayload) -> HubCachePayload {
        let sessionIndex = caches.sessionIndex.mapValues { sessions in
            var uniqueByID: [UUID: Session] = [:]
            for session in sessions {
                uniqueByID[session.id] = session
            }
            return uniqueByID.values.sorted { $0.startedAt < $1.startedAt }
        }
        let drafts = caches.drafts.filter { propertyID, draft in
            draft.deletedAt == nil &&
            sessionIndex[propertyID]?.contains(where: { $0.id == draft.id }) == true
        }
        let pending = caches.pending.filter { propertyID, pendingSession in
            pendingSession.deletedAt == nil &&
            sessionIndex[propertyID]?.contains(where: { $0.id == pendingSession.id }) == true
        }
        return HubCachePayload(
            sessionIndex: sessionIndex,
            drafts: drafts,
            pending: pending,
            meta: caches.meta,
            includesSessionDetails: caches.includesSessionDetails
        )
    }
}
