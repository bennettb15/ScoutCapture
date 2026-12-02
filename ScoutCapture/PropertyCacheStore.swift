import Foundation

/// Property list cache state used by startup, refresh, and row reconciliation.
/// The backing store may be local files or a replacement cache implementation.
enum PropertyCacheSource: String {
    case iCloudSmallManifest = "icloud-small"
    case localSnapshot = "local-snapshot"
    case fullFallback = "full-fallback"
}

struct PropertyCacheSnapshot {
    let properties: [Property]
    let organizations: [Organization]
    let source: PropertyCacheSource
}

protocol PropertyCacheStoring {
    func fetchProperties() throws -> [Property]
    func fetchOrganizations() throws -> [Organization]
    func fetchHubIndex(downloadTimeout: TimeInterval) throws -> PropertyCacheSnapshot?
    func fetchLocalHubIndex() throws -> PropertyCacheSnapshot?
    func replace(properties: [Property], organizations: [Organization]) throws
    func fingerprint() -> String
}

struct LocalPropertyCacheStore: PropertyCacheStoring {
    let store: LocalStore

    func fetchProperties() throws -> [Property] { try store.fetchProperties() }
    func fetchOrganizations() throws -> [Organization] { try store.fetchOrganizations() }
    func fetchHubIndex(downloadTimeout: TimeInterval) throws -> PropertyCacheSnapshot? {
        try store.fetchPropertyAndOrganizationStateFromHubIndex(downloadTimeout: downloadTimeout)
    }
    func fetchLocalHubIndex() throws -> PropertyCacheSnapshot? {
        try store.fetchPropertyAndOrganizationStateFromLocalHubIndexCache()
    }
    func replace(properties: [Property], organizations: [Organization]) throws {
        try store.replacePropertyListCacheAtomically(properties: properties, organizations: organizations)
    }
    func fingerprint() -> String { store.propertiesLedgerFingerprint() }
}
