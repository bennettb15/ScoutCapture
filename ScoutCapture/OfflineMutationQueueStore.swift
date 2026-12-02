import Foundation

struct OfflineQueuedMutation: Codable, Equatable, Identifiable {
    enum Status: String, Codable {
        case pending
        case inFlight = "in_flight"
        case failed
        case completed
    }

    let id: UUID
    var entityType: String
    var entityID: UUID
    var organizationID: UUID
    var propertyID: UUID?
    var sessionID: UUID?
    var operation: String
    var payloadData: Data
    var idempotencyKey: String
    var createdAt: Date
    var updatedAt: Date
    var attemptCount: Int
    var lastAttemptAt: Date?
    var nextAttemptAt: Date?
    var lastError: String?
    var status: Status
    var acknowledgedAt: Date?
    var acknowledgedReason: String?
    var acknowledgedClassification: String?
    var acknowledgementSource: String?

    init(
        id: UUID = UUID(),
        entityType: String,
        entityID: UUID,
        organizationID: UUID,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil,
        operation: String,
        payloadData: Data,
        idempotencyKey: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        attemptCount: Int = 0,
        lastAttemptAt: Date? = nil,
        nextAttemptAt: Date? = nil,
        lastError: String? = nil,
        status: Status = .pending,
        acknowledgedAt: Date? = nil,
        acknowledgedReason: String? = nil,
        acknowledgedClassification: String? = nil,
        acknowledgementSource: String? = nil
    ) {
        self.id = id
        self.entityType = entityType
        self.entityID = entityID
        self.organizationID = organizationID
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.operation = operation
        self.payloadData = payloadData
        self.idempotencyKey = idempotencyKey
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.attemptCount = attemptCount
        self.lastAttemptAt = lastAttemptAt
        self.nextAttemptAt = nextAttemptAt
        self.lastError = lastError
        self.status = status
        self.acknowledgedAt = acknowledgedAt
        self.acknowledgedReason = acknowledgedReason
        self.acknowledgedClassification = acknowledgedClassification
        self.acknowledgementSource = acknowledgementSource
    }

    var isAcknowledgedHistoricalDebt: Bool {
        acknowledgedAt != nil
    }
}

/// Durable queue boundary for offline writes. The adapter retains LocalStore's
/// ordering, idempotency handling, and persistence notifications.
protocol OfflineMutationQueueStoring {
    func fetchQueuedMutations() throws -> [OfflineQueuedMutation]
    @discardableResult func appendQueuedMutation(_ mutation: OfflineQueuedMutation) throws -> OfflineQueuedMutation
    @discardableResult func updateQueuedMutation(_ mutation: OfflineQueuedMutation) throws -> OfflineQueuedMutation
    @discardableResult func updateQueuedMutations(_ mutations: [OfflineQueuedMutation]) throws -> [OfflineQueuedMutation]
    func removeQueuedMutation(id: UUID) throws
}

struct LocalOfflineMutationQueueStore: OfflineMutationQueueStoring {
    let store: LocalStore

    func fetchQueuedMutations() throws -> [OfflineQueuedMutation] {
        try store.fetchQueuedMutations()
    }

    func appendQueuedMutation(_ mutation: OfflineQueuedMutation) throws -> OfflineQueuedMutation {
        try store.appendQueuedMutation(mutation)
    }

    func updateQueuedMutation(_ mutation: OfflineQueuedMutation) throws -> OfflineQueuedMutation {
        try store.updateQueuedMutation(mutation)
    }

    func updateQueuedMutations(_ mutations: [OfflineQueuedMutation]) throws -> [OfflineQueuedMutation] {
        try store.updateQueuedMutations(mutations)
    }

    func removeQueuedMutation(id: UUID) throws {
        try store.removeQueuedMutation(id: id)
    }
}
