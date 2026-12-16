import Foundation

struct DraftCheckpointPolicy {
    /// A returning device may still carry photos from completed visits inside
    /// its local draft metadata. The verified current-session checkpoint can
    /// replace that copy only when every omitted photo already belongs to a
    /// different cloud-backed session. Unsent current-session work is checked
    /// separately by the caller and always blocks replacement.
    static func canReplaceCarryForwardDraftMetadata(
        local: SessionMetadata, snapshot: SessionMetadata, expectedBucket: String
    ) -> Bool {
        guard local.status == .draft, snapshot.status == .draft,
              local.propertyID == snapshot.propertyID,
              local.sessionID == snapshot.sessionID else { return false }
        let snapshotIDs = Set(snapshot.shots.map(\.shotID))
        let omitted = local.shots.filter { !snapshotIDs.contains($0.shotID) }
        guard !omitted.isEmpty,
              Set(local.issues.map(\.issueID)).isSubset(of: Set(snapshot.issues.map(\.issueID))),
              Set(local.guidedShots.map(\.id)).isSubset(of: Set(snapshot.guidedShots.map(\.id))) else {
            return false
        }
        return omitted.allSatisfy { shot in
            !storedInSession(shot, sessionID: local.sessionID) &&
                shot.uploadState == "uploaded" &&
                shot.storageBucket == expectedBucket &&
                trimmedNonEmpty(shot.storagePath) != nil &&
                trimmedNonEmpty(shot.checksumSHA256)?.count == 64
        }
    }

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
            // Earlier completed visits remain server history. Including their
            // carried-forward shots makes a draft checkpoint disagree with the
            // current session's server shot count and blocks a safe move.
            storedInSession(shot, sessionID: metadata.sessionID) &&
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
                let replacements = recoverable.shots.filter {
                    $0.isGuided && $0.lifecycleState == .active &&
                        $0.supersedesShotID == capturedID
                }
                if replacements.count == 1, let replacement = replacements.first {
                    task.shot = Shot(id: replacement.shotID, capturedAt: replacement.createdAt)
                    task.isCompleted = true
                } else {
                    task.shot = nil
                    task.isCompleted = false
                }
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

    private static func storedInSession(_ shot: ShotMetadata, sessionID: UUID) -> Bool {
        // ShotMetadata's legacy sessionID is not written to current JSON; its
        // decoder invents a UUID when absent. The uploaded original's canonical
        // path carries the actual session and shot IDs.
        guard let path = trimmedNonEmpty(shot.storagePath) else { return false }
        let parts = path.components(separatedBy: "/")
        return parts.count == 5 && parts[0] == "sessions" &&
            UUID(uuidString: parts[1]) == sessionID && parts[2] == "shots" &&
            UUID(uuidString: parts[3]) == shot.shotID && !parts[4].isEmpty
    }

    static func retryDelay(
        afterFailureCount attempts: Int,
        isNetworkAvailable: Bool
    ) -> TimeInterval? {
        guard attempts < 5, isNetworkAvailable else { return nil }
        return min(120, Double(15 * attempts))
    }
}
