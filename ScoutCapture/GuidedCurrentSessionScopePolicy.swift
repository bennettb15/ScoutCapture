import Foundation

struct GuidedCurrentSessionScopePolicy {
    func scope(
        _ guidedShots: [GuidedShot],
        sessionID: UUID?,
        session: Session?,
        metadata: SessionMetadata?,
        photoAvailable: (String) -> Bool
    ) -> [GuidedShot] {
        guard let sessionID, let session, let metadata else {
            return guidedShots.map { guided in
                var scoped = guided
                scoped.shot = nil
                scoped.isCompleted = false
                scoped.skipReason = nil
                scoped.skipReasonNote = nil
                scoped.skipSessionID = nil
                return scoped
            }
        }

        let sessionShotIDs = Set(metadata.shots.map(\.shotID))
        return guidedShots.map { guided in
            var scoped = guided
            if let shot = guided.shot {
                let rawPath = shot.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let belongsToSession =
                    sessionShotIDs.contains(shot.id) &&
                    shot.capturedAt >= session.startedAt &&
                    (session.endedAt.map { shot.capturedAt <= $0 } ?? true) &&
                    !rawPath.isEmpty &&
                    photoAvailable(rawPath)
                if belongsToSession {
                    scoped.isCompleted = true
                } else {
                    if !rawPath.isEmpty {
                        let existingReferencePath = scoped.referenceImagePath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let existingReferenceID = scoped.referenceImageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        if existingReferencePath.isEmpty {
                            scoped.referenceImagePath = rawPath
                        }
                        if existingReferenceID.isEmpty {
                            scoped.referenceImageLocalIdentifier = rawPath
                        }
                    }
                    scoped.isCompleted = false
                }
            } else {
                scoped.isCompleted = false
            }

            if scoped.skipSessionID != sessionID {
                scoped.skipReason = nil
                scoped.skipReasonNote = nil
                scoped.skipSessionID = nil
            }
            return scoped
        }
    }
}
