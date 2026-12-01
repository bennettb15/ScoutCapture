import Foundation

// Property read shapes used by sync, recovery, diagnostics, and the property hub.
struct DivergenceRemotePropertyRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let captureProfile: String?
    let isArchived: Bool?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case captureProfile = "capture_profile"
        case isArchived = "is_archived"
        case deletedAt = "deleted_at"
    }
}

struct RemotePropertyIdentityRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let name: String

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case name
    }
}

struct RemotePropertyDeltaRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let folderID: String?
    let captureProfile: String?
    let clientName: String?
    let clientEmail: String?
    let clientPhone: String?
    let name: String
    let addressLine1: String?
    let city: String?
    let state: String?
    let postalCode: String?
    let baselineSessionID: UUID?
    let isArchived: Bool
    let createdAt: Date
    let updatedAt: Date
    let updatedBy: UUID?
    let revision: Int64?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case folderID = "folder_id"
        case captureProfile = "capture_profile"
        case clientName = "client_name"
        case clientEmail = "client_email"
        case clientPhone = "client_phone"
        case name
        case addressLine1 = "address_line1"
        case city
        case state
        case postalCode = "postal_code"
        case baselineSessionID = "baseline_session_id"
        case isArchived = "is_archived"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
        case revision
        case deletedAt = "deleted_at"
    }
}

struct RemotePropertyFreshnessRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let updatedAt: Date
    let revision: Int64?
    let deletedAt: Date?
    let isArchived: Bool
    let captureProfile: String?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case updatedAt = "updated_at"
        case revision
        case deletedAt = "deleted_at"
        case isArchived = "is_archived"
        case captureProfile = "capture_profile"
    }
}

struct CanonicalReadRemotePropertyRecord: Decodable {
    let id: UUID
    let orgID: UUID
    let updatedAt: Date?
    let revision: Int64?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case updatedAt = "updated_at"
        case revision
        case deletedAt = "deleted_at"
    }
}

struct SupabaseRowUpdatedAtRecord: Decodable {
    let id: UUID
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case updatedAt = "updated_at"
    }
}

struct SessionSnapshotRemotePropertyPreflightRow: Codable {
    let id: UUID
    let orgID: UUID
    let isArchived: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case isArchived = "is_archived"
    }
}

struct RecentlyDeletedPropertyRecord: Equatable, Identifiable, Decodable {
    let id: UUID
    let orgID: UUID
    let name: String
    let clientName: String?
    let addressLine1: String?
    let addressLine2: String?
    let city: String?
    let state: String?
    let postalCode: String?
    let countryCode: String?
    let isArchived: Bool
    let deletedAt: Date
    let updatedAt: Date
    let revision: Int

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case name
        case clientName = "client_name"
        case addressLine1 = "address_line1"
        case addressLine2 = "address_line2"
        case city
        case state
        case postalCode = "postal_code"
        case countryCode = "country_code"
        case isArchived = "is_archived"
        case deletedAt = "deleted_at"
        case updatedAt = "updated_at"
        case revision
    }
}

struct PropertyCaptureProfileReadRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let captureProfile: String?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case captureProfile = "capture_profile"
    }
}

protocol PropertySupportReadRepository {
    func deltas(organizationID: UUID, updatedAfter: Date?) async throws -> [RemotePropertyDeltaRecord]
    func shadowTimestamp(propertyID: UUID, organizationID: UUID) async throws -> Date?
    func divergence(organizationID: UUID) async throws -> [DivergenceRemotePropertyRecord]
    func canonical(organizationID: UUID, propertyID: UUID) async throws -> [CanonicalReadRemotePropertyRecord]
    func activeParent(propertyID: UUID) async throws -> SessionSnapshotRemotePropertyPreflightRow?
    func exists(propertyID: UUID, organizationID: UUID) async throws -> Bool
    func identities(organizationID: UUID) async throws -> [RemotePropertyIdentityRecord]
    func identity(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyIdentityRecord?
    func freshness(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyFreshnessRecord?
    func delta(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyDeltaRecord?
    func propertyIDs(organizationID: UUID) async throws -> Set<UUID>
    func captureProfile(propertyID: UUID, organizationID: UUID) async throws -> PropertyCaptureProfileReadRecord?
    func baselineSessionID(propertyID: UUID, organizationID: UUID) async throws -> UUID?
    func recentlyDeleted(organizationID: UUID) async throws -> [RecentlyDeletedPropertyRecord]
}
