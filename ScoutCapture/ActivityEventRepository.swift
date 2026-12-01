import Foundation

struct ActivityEventRecord {
    let id: UUID
    let organizationID: UUID
    let sessionID: UUID?
    let propertyID: UUID?
    let actorUserID: UUID?
    let eventType: String
    let payloadJSON: Data
    let createdAt: Date
}

struct ActivityEventWrite {
    let organizationID: UUID
    let sessionID: UUID?
    let propertyID: UUID?
    let eventType: String
    let payloadJSON: Data
}

protocol ActivityEventRepository {
    func organizationEvents(organizationID: UUID, limit: Int) async throws -> [ActivityEventRecord]
    func propertyEvents(organizationID: UUID, propertyID: UUID, limit: Int) async throws -> [ActivityEventRecord]
    func sessionEvents(organizationID: UUID, sessionIDs: [UUID], limit: Int) async throws -> [ActivityEventRecord]
    func insert(_ event: ActivityEventWrite) async throws
}
