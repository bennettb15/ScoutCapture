import Foundation

struct DraftCheckpointPolicy {
    static func fingerprint(
        rawSessionJSONSHA256: String,
        notes: String?,
        sha256Hex: (Data) -> String
    ) -> String {
        sha256Hex(Data("\(rawSessionJSONSHA256)|\(notes ?? "")".utf8))
    }

    /// A checkpoint may expose only photos with a complete verified cloud identity.
    /// Guided tasks tied to a local-only photo become pending on a new device.
    static func cloudRecoverableMetadata(
        _ metadata: SessionMetadata, expectedBucket: String
    ) -> SessionMetadata {
        var recoverable = metadata
        recoverable.shots = metadata.shots.filter { shot in
            shot.uploadState == "uploaded" &&
                shot.storageBucket == expectedBucket &&
                trimmedNonEmpty(shot.storagePath) != nil &&
                trimmedNonEmpty(shot.checksumSHA256)?.count == 64
        }
        let recoverableIDs = Set(recoverable.shots.map(\.shotID))
        recoverable.guidedShots = LocalConflictRules.collapseDuplicateCapturedGuidedRows(
            metadata.guidedShots, shots: metadata.shots
        ).map { guided in
            var task = guided
            if let capturedID = task.shot?.id, !recoverableIDs.contains(capturedID) {
                task.shot = nil
                task.isCompleted = false
            }
            return task
        }
        return recoverable
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func retryDelay(
        afterFailureCount attempts: Int,
        isNetworkAvailable: Bool
    ) -> TimeInterval? {
        guard attempts < 5, isNetworkAvailable else { return nil }
        return min(120, Double(15 * attempts))
    }
}
