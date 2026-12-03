import Foundation

/// Stable preview failure codes used by diagnostics and retry classification.
enum SessionSnapshotPreviewFailure: Error {
    case sessionJSONMissingOrUnreadable
    case sessionJSONIDMismatch
    case checksumGenerationFailed

    nonisolated var stableReason: String {
        switch self {
        case .sessionJSONMissingOrUnreadable: "session_json_missing_or_unreadable"
        case .sessionJSONIDMismatch: "session_json_id_mismatch"
        case .checksumGenerationFailed: "checksum_generation_failed"
        }
    }
}

struct SessionSnapshotUploadRetryPolicy {
    static func beginAttempt(_ item: SnapshotUploadRetryWorkItem, at now: Date) -> SnapshotUploadRetryWorkItem {
        var inFlight = item
        inFlight.status = .inFlight
        inFlight.attemptCount += 1
        inFlight.lastAttemptAt = now
        inFlight.nextAttemptAt = nil
        inFlight.lastError = nil
        inFlight.updatedAt = now
        return inFlight
    }

    static func failedAttempt(
        _ item: SnapshotUploadRetryWorkItem,
        error: Error,
        sanitizedMessage: String,
        attemptedAt: Date,
        updatedAt: Date
    ) -> SnapshotUploadRetryWorkItem {
        let terminalReason = terminalReason(for: error)
        var failed = item
        failed.status = terminalReason == nil ? .failed : .terminalFailed
        failed.lastError = terminalReason ?? sanitizedMessage
        failed.lastAttemptAt = attemptedAt
        failed.nextAttemptAt = terminalReason == nil
            ? attemptedAt.addingTimeInterval(OfflineReplaySelectionPolicy.backoffInterval(forAttemptCount: failed.attemptCount))
            : nil
        failed.updatedAt = updatedAt
        return failed
    }

    static func terminalReason(for error: Error) -> String? {
        if let preview = error as? SessionSnapshotPreviewFailure {
            return preview.stableReason
        }
        if error.localizedDescription.contains("archive_snapshot_missing_or_invalid") {
            return "archive_snapshot_missing_or_invalid"
        }
        return nil
    }
}
