import Foundation

struct GuidedCurrentMediaHydrationPlan {
    func requests(
        propertyID: UUID,
        sessionID: UUID,
        metadata: SessionMetadata,
        localMediaExists: (String) -> Bool
    ) -> [FastLaneMediaRestoreRequest] {
        guard metadata.propertyID == propertyID,
              metadata.sessionID == sessionID else {
            return []
        }

        return Array(Set(metadata.shots.compactMap { shot in
            guard LocalConflictRules.shotMetadataIsOrdinaryGuidedWork(shot),
                  shot.sessionID == sessionID,
                  shot.lifecycleState.isActiveForDefaultWorkflows else {
                return nil
            }
            let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !relativePath.isEmpty, !localMediaExists(relativePath) else {
                return nil
            }
            return FastLaneMediaRestoreRequest(
                propertyID: propertyID,
                sessionID: sessionID,
                shotID: shot.shotID,
                relativePathOverride: relativePath
            )
        }))
        .sorted {
            if $0.sessionID != $1.sessionID {
                return $0.sessionID.uuidString < $1.sessionID.uuidString
            }
            return $0.shotID.uuidString < $1.shotID.uuidString
        }
    }
}
