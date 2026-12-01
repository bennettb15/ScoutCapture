import Foundation

struct HubBackingState {
    let properties: [Property]
    let organizations: [Organization]
    let sessionIndex: [UUID: [Session]]
    let drafts: [UUID: Session]
    let pending: [UUID: Session]
    let meta: [UUID: HubPropertyMeta]
}

protocol HubCacheStateReducing {
    func reduce(
        current: HubBackingState,
        properties: [Property],
        organizations: [Organization],
        caches: HubCachePayload
    ) -> HubBackingState
}

struct HubCacheStateReducer: HubCacheStateReducing {
    func reduce(
        current: HubBackingState,
        properties: [Property],
        organizations: [Organization],
        caches: HubCachePayload
    ) -> HubBackingState {
        HubBackingState(
            properties: properties,
            organizations: organizations,
            sessionIndex: caches.includesSessionDetails ? caches.sessionIndex : current.sessionIndex,
            drafts: caches.includesSessionDetails ? caches.drafts : current.drafts,
            pending: caches.includesSessionDetails ? caches.pending : current.pending,
            meta: caches.meta
        )
    }
}
