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
                isCurrentSessionCloudShot(shot, sessionID: metadata.sessionID) &&
                trimmedNonEmpty(shot.checksumSHA256)?.count == 64
        }
        let recoverableIDs = Set(recoverable.shots.map(\.shotID))
        recoverable.guidedShots = metadata.guidedShots.map { guided in
            var task = guided
            if let capturedID = task.shot?.id, !recoverableIDs.contains(capturedID) {
                task.shot = nil
                task.isCompleted = false
            }
            return task
        }
        return recoverable
    }

    /// Follow-up metadata can carry reference photos from an earlier visit.
    /// Their cloud originals belong to that earlier session, not this draft.
    static func isCurrentSessionCloudShot(_ shot: ShotMetadata, sessionID: UUID) -> Bool {
        guard let path = trimmedNonEmpty(shot.storagePath) else { return false }
        let components = path.split(separator: "/").map { $0.lowercased() }
        return zip(components, components.dropFirst()).contains { parent, value in
            parent == "sessions" && value == sessionID.uuidString.lowercased()
        }
    }

    /// A move may replace a local follow-up cache when its only extra photos
    /// are uploaded references from earlier visits. Never discard new work.
    static func canReplaceLocalDraftForMove(
        local: SessionMetadata,
        snapshot: SessionMetadata,
        expectedBucket: String
    ) -> Bool {
        guard local.status == .draft, snapshot.status == .draft,
              local.sessionID == snapshot.sessionID,
              local.propertyID == snapshot.propertyID,
              local.issues.count <= snapshot.issues.count else { return false }
        let snapshotShots = Dictionary(uniqueKeysWithValues: snapshot.shots.map { ($0.shotID, $0) })
        let safelyReferencedIDs = Set(local.shots.compactMap { shot -> UUID? in
            guard snapshotShots[shot.shotID] == nil,
                  shot.uploadState == "uploaded",
                  shot.storageBucket == expectedBucket,
                  !isCurrentSessionCloudShot(shot, sessionID: local.sessionID),
                  trimmedNonEmpty(shot.storagePath) != nil,
                  trimmedNonEmpty(shot.checksumSHA256)?.count == 64 else { return nil }
            return shot.shotID
        })
        let snapshotGuidedIDs = Set(snapshot.guidedShots.map(\.id))
        guard local.guidedShots.allSatisfy({ guided in
            if snapshotGuidedIDs.contains(guided.id) { return true }
            guard let referencedID = guided.shot?.id,
                  safelyReferencedIDs.contains(referencedID) else { return false }
            return guided.isCompleted && !guided.isRetired && guided.skipReason == nil
        }) else { return false }
        return local.shots.allSatisfy { shot in
            if let remote = snapshotShots[shot.shotID] {
                return shot.uploadState == "uploaded" &&
                    shot.storageBucket == remote.storageBucket &&
                    shot.storagePath == remote.storagePath &&
                    shot.checksumSHA256 == remote.checksumSHA256
            }
            return safelyReferencedIDs.contains(shot.shotID)
        }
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
