import Foundation

/// Projects persisted snapshot upload work into current session and property cloud state.
struct SnapshotCloudStatusProjector {
    static func makeSessionSnapshotCloudStatusBySessionID(
        records: [SnapshotUploadStatusRecord],
        retryItems: [SnapshotUploadRetryWorkItem]
    ) -> [UUID: SnapshotCloudStatus] {
        let uploadedRecords = records.filter { $0.status == .uploaded }
        let activeRetryItems = retryItems.filter {
            !Self.sessionSnapshotRetryItem($0, isSupersededByUploadedStatusRecords: uploadedRecords)
        }
        let recordStatuses = records.map { record in
            if let retryItem = Self.sessionSnapshotRetryItem(for: record, retryItems: activeRetryItems),
               retryItem.status != .terminalFailed {
                return SnapshotCloudStatus(
                    state: Self.cloudState(for: retryItem.status),
                    snapshotID: retryItem.snapshotID,
                    organizationID: retryItem.organizationID,
                    propertyID: retryItem.propertyID,
                    sessionID: retryItem.sessionID,
                    triggerSource: retryItem.triggerSource,
                    reason: record.reason,
                    generatedAt: retryItem.generatedAt,
                    updatedAt: max(record.updatedAt, retryItem.updatedAt)
                )
            }
            return SnapshotCloudStatus(
                state: Self.cloudState(for: record.status),
                snapshotID: record.snapshotID,
                organizationID: record.organizationID,
                propertyID: record.propertyID,
                sessionID: record.sessionID,
                triggerSource: record.triggerSource,
                reason: record.reason,
                generatedAt: record.generatedAt,
                updatedAt: record.updatedAt
            )
        }
        let retryStatuses = activeRetryItems.map { item in
            SnapshotCloudStatus(
                state: Self.cloudState(for: item.status),
                snapshotID: item.snapshotID,
                organizationID: item.organizationID,
                propertyID: item.propertyID,
                sessionID: item.sessionID,
                triggerSource: item.triggerSource,
                reason: nil,
                generatedAt: item.generatedAt,
                updatedAt: item.updatedAt
            )
        }
        return (recordStatuses + retryStatuses).reduce(into: [:]) { partial, status in
            guard let existing = partial[status.sessionID] else {
                partial[status.sessionID] = status
                return
            }
            if Self.sessionSnapshotCloudStatus(status, isNewerThan: existing) {
                partial[status.sessionID] = status
            }
        }
    }

    static func makePropertyRowSnapshotCloudStatusByPropertyID(
        statuses: [SnapshotCloudStatus]
    ) -> [UUID: SnapshotCloudStatus] {
        statuses.reduce(into: [:]) { partial, status in
            guard let existing = partial[status.propertyID] else {
                partial[status.propertyID] = status
                return
            }
            if sessionSnapshotCloudStatus(status, isNewerThan: existing) {
                partial[status.propertyID] = status
            }
        }
    }

    static func sessionSnapshotRetryItem(
        for record: SnapshotUploadStatusRecord,
        retryItems: [SnapshotUploadRetryWorkItem]
    ) -> SnapshotUploadRetryWorkItem? {
        guard record.status == .failed else { return nil }
        return retryItems.first { item in
            item.organizationID == record.organizationID &&
            item.propertyID == record.propertyID &&
            item.sessionID == record.sessionID &&
            (
                item.snapshotID == record.snapshotID ||
                item.idempotencyKey == record.idempotencyKey
            )
        }
    }

    static func sessionSnapshotCloudStatus(
        _ candidate: SnapshotCloudStatus,
        isNewerThan existing: SnapshotCloudStatus
    ) -> Bool {
        if candidate.generatedAt != existing.generatedAt {
            return candidate.generatedAt > existing.generatedAt
        }
        if candidate.updatedAt != existing.updatedAt {
            return candidate.updatedAt > existing.updatedAt
        }
        if candidate.snapshotID != existing.snapshotID {
            return candidate.snapshotID.uuidString < existing.snapshotID.uuidString
        }
        return candidate.state.rawValue < existing.state.rawValue
    }

    static func sessionSnapshotRetryItem(
        _ item: SnapshotUploadRetryWorkItem,
        isSupersededByUploadedStatusRecords records: [SnapshotUploadStatusRecord]
    ) -> Bool {
        records.contains { record in
            record.status == .uploaded &&
            record.organizationID == item.organizationID &&
            record.propertyID == item.propertyID &&
            record.sessionID == item.sessionID &&
            (
                record.snapshotID == item.snapshotID ||
                record.idempotencyKey == item.idempotencyKey
            )
        }
    }

    private static func cloudState(
        for status: SnapshotUploadRetryWorkItem.Status
    ) -> SnapshotCloudState {
        switch status {
        case .pending:
            return .queued
        case .inFlight:
            return .uploading
        case .failed:
            return .retryScheduled
        case .terminalFailed:
            return .failed
        }
    }

    static func statusRecordStatus(
        for status: SnapshotUploadRetryWorkItem.Status
    ) -> SnapshotUploadStatusRecord.Status {
        switch status {
        case .pending:
            return .queued
        case .inFlight:
            return .uploading
        case .failed:
            return .retryScheduled
        case .terminalFailed:
            return .failed
        }
    }

    static func statusRecordStatus(
        for state: SnapshotCloudState
    ) -> SnapshotUploadStatusRecord.Status {
        switch state {
        case .queued:
            return .queued
        case .uploading:
            return .uploading
        case .retryScheduled:
            return .retryScheduled
        case .failed:
            return .failed
        case .uploaded:
            return .uploaded
        }
    }

    private static func cloudState(
        for status: SnapshotUploadStatusRecord.Status
    ) -> SnapshotCloudState {
        switch status {
        case .queued:
            return .queued
        case .uploading:
            return .uploading
        case .retryScheduled:
            return .retryScheduled
        case .failed:
            return .failed
        case .uploaded:
            return .uploaded
        }
    }

}
