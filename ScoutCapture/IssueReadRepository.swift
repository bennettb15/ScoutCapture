import Foundation

struct RemoteOnlySessionDetailObservationRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let sessionID: UUID?
    let updatedAt: Date?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case sessionID = "session_id"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct CanonicalReadRemoteObservationRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let sessionID: UUID?
    let status: String?
    let updatedAt: Date?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case status
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RemoteObservationUpdateReplayRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let observationID: UUID?
    let sessionID: UUID?
    let shotID: UUID?
    let updateType: String?
    let status: String?
    let priority: String?
    let trade: String?
    let updatedAt: Date?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case observationID = "observation_id"
        case sessionID = "session_id"
        case shotID = "shot_id"
        case updateType = "update_type"
        case status
        case priority
        case trade
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RemotePortalPunchlistObservationRecord: Decodable {
    let id: UUID
    let propertyID: UUID?
    let sessionID: UUID?
    let shotID: UUID?
    let title: String?
    let detail: String?
    let status: String?
    let priority: String?
    let trade: String?
    let updatedAt: Date?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case propertyID = "property_id"
        case sessionID = "session_id"
        case shotID = "shot_id"
        case title
        case detail
        case status
        case priority
        case trade
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RemotePortalPunchlistActivityRecord: Decodable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let observationID: UUID?
    let shotID: UUID?
    let activityType: String?
    let fromValue: String?
    let toValue: String?
    let note: String?
    let createdBy: UUID?
    let createdAt: Date?
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case observationID = "observation_id"
        case shotID = "shot_id"
        case activityType = "activity_type"
        case fromValue = "from_value"
        case toValue = "to_value"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case deletedAt = "deleted_at"
    }
}

protocol IssueReadRepository {
    func remoteOnlyObservations(organizationID: UUID) async throws -> [RemoteOnlySessionDetailObservationRecord]
    func canonicalObservations(organizationID: UUID, sessionID: UUID) async throws -> [CanonicalReadRemoteObservationRecord]
    func observations(ids: [UUID], organizationID: UUID?) async throws -> [CanonicalReadRemoteObservationRecord]
    func canonicalObservationUpdates(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteObservationUpdateReplayRecord]
    func observationUpdates(ids: [UUID]) async throws -> [RemoteObservationUpdateReplayRecord]
    func naturalObservationUpdates(sessionIDs: [UUID], observationIDs: [UUID], updateTypes: [String]) async throws -> [RemoteObservationUpdateReplayRecord]
    func overlayObservations(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistObservationRecord]
    func overlayUpdates(organizationID: UUID, propertyID: UUID) async throws -> [RemoteObservationUpdateReplayRecord]
    func overlayActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord]
    func guidedNotes(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord]
    func noteActivities(organizationID: UUID, propertyID: UUID) async throws -> [RemotePortalPunchlistActivityRecord]
}
