import Foundation

struct SnapshotUploadRetryWorkItem: Codable, Equatable, Identifiable {
    enum Status: String, Codable {
        case pending
        case inFlight = "in_flight"
        case failed
        case terminalFailed = "terminal_failed"
    }

    let id: UUID
    let snapshotID: UUID
    let organizationID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let snapshotKind: String
    let trigger: String
    let triggerSource: String
    var archivePath: String
    var storageBucket: String
    var storagePath: String
    let generatedAt: Date
    var sourceDeviceID: String?
    let idempotencyKey: String
    var storageUploadCompleted: Bool
    var rowInsertCompleted: Bool
    var createdAt: Date
    var updatedAt: Date
    var attemptCount: Int
    var lastAttemptAt: Date?
    var nextAttemptAt: Date?
    var lastError: String?
    var status: Status

    init(
        id: UUID = UUID(),
        snapshotID: UUID,
        organizationID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        snapshotKind: String,
        trigger: String,
        triggerSource: String,
        archivePath: String,
        storageBucket: String,
        storagePath: String,
        generatedAt: Date,
        sourceDeviceID: String?,
        idempotencyKey: String,
        storageUploadCompleted: Bool = false,
        rowInsertCompleted: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        attemptCount: Int = 0,
        lastAttemptAt: Date? = nil,
        nextAttemptAt: Date? = nil,
        lastError: String? = nil,
        status: Status = .pending
    ) {
        self.id = id
        self.snapshotID = snapshotID
        self.organizationID = organizationID
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.snapshotKind = snapshotKind
        self.trigger = trigger
        self.triggerSource = triggerSource
        self.archivePath = archivePath
        self.storageBucket = storageBucket
        self.storagePath = storagePath
        self.generatedAt = generatedAt
        self.sourceDeviceID = sourceDeviceID
        self.idempotencyKey = idempotencyKey
        self.storageUploadCompleted = storageUploadCompleted
        self.rowInsertCompleted = rowInsertCompleted
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.attemptCount = attemptCount
        self.lastAttemptAt = lastAttemptAt
        self.nextAttemptAt = nextAttemptAt
        self.lastError = lastError
        self.status = status
    }
}

struct SnapshotUploadStatusRecord: Codable, Equatable, Identifiable {
    enum Status: String, Codable {
        case queued
        case uploading
        case retryScheduled = "retry_scheduled"
        case failed
        case uploaded
    }

    let id: String
    let snapshotID: UUID
    let organizationID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let snapshotKind: String
    let trigger: String
    let triggerSource: String
    let idempotencyKey: String
    let storagePath: String
    let generatedAt: Date
    var status: Status
    var reason: String?
    var updatedAt: Date

    init(
        snapshotID: UUID,
        organizationID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        snapshotKind: String,
        trigger: String,
        triggerSource: String,
        idempotencyKey: String,
        storagePath: String,
        generatedAt: Date,
        status: Status,
        reason: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = idempotencyKey
        self.snapshotID = snapshotID
        self.organizationID = organizationID
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.snapshotKind = snapshotKind
        self.trigger = trigger
        self.triggerSource = triggerSource
        self.idempotencyKey = idempotencyKey
        self.storagePath = storagePath
        self.generatedAt = generatedAt
        self.status = status
        self.reason = reason
        self.updatedAt = updatedAt
    }
}

/// Storage boundary for snapshot upload attempts and visible cloud status.
protocol SnapshotUploadWorkStoring {
    func fetchSessionSnapshotUploadRetryWorkItems(downloadTimeout: TimeInterval) throws -> [SnapshotUploadRetryWorkItem]
    @discardableResult func upsertSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem
    @discardableResult func updateSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem
    func removeSessionSnapshotUploadRetryWorkItem(id: UUID) throws
    func fetchSessionSnapshotUploadStatusRecords(downloadTimeout: TimeInterval) throws -> [SnapshotUploadStatusRecord]
    @discardableResult func upsertSessionSnapshotUploadStatusRecord(_ record: SnapshotUploadStatusRecord) throws -> SnapshotUploadStatusRecord
}

struct LocalSnapshotUploadWorkStore: SnapshotUploadWorkStoring {
    let store: LocalStore

    func fetchSessionSnapshotUploadRetryWorkItems(downloadTimeout: TimeInterval = 0) throws -> [SnapshotUploadRetryWorkItem] {
        try store.fetchSessionSnapshotUploadRetryWorkItems(downloadTimeout: downloadTimeout)
    }

    func upsertSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem {
        try store.upsertSessionSnapshotUploadRetryWorkItem(item)
    }

    func updateSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem {
        try store.updateSessionSnapshotUploadRetryWorkItem(item)
    }

    func removeSessionSnapshotUploadRetryWorkItem(id: UUID) throws {
        try store.removeSessionSnapshotUploadRetryWorkItem(id: id)
    }

    func fetchSessionSnapshotUploadStatusRecords(downloadTimeout: TimeInterval = 0) throws -> [SnapshotUploadStatusRecord] {
        try store.fetchSessionSnapshotUploadStatusRecords(downloadTimeout: downloadTimeout)
    }

    func upsertSessionSnapshotUploadStatusRecord(_ record: SnapshotUploadStatusRecord) throws -> SnapshotUploadStatusRecord {
        try store.upsertSessionSnapshotUploadStatusRecord(record)
    }
}
