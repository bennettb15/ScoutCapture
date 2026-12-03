import Foundation

/// Deterministic order and readiness for persisted snapshot upload retries.
struct SessionSnapshotUploadRetrySelectionPolicy {
    static func ordered(_ items: [SnapshotUploadRetryWorkItem]) -> [SnapshotUploadRetryWorkItem] {
        items.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    static func shouldReplay(_ item: SnapshotUploadRetryWorkItem, now: Date) -> Bool {
        switch item.status {
        case .pending:
            return true
        case .failed:
            return item.nextAttemptAt.map { now >= $0 } ?? true
        case .inFlight, .terminalFailed:
            return false
        }
    }

    static func isWaitingForBackoff(_ item: SnapshotUploadRetryWorkItem, now: Date) -> Bool {
        item.status == .failed && item.nextAttemptAt.map { now < $0 } == true
    }
}
