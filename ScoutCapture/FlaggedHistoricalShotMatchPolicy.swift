import Foundation

struct FlaggedHistoricalShotMatchPolicy {
    func mostRecent(
        in metadata: SessionMetadata?,
        observation: Observation,
        observationShotIDs: Set<UUID>
    ) -> (shot: ShotMetadata, matchBy: String)? {
        guard let metadata else { return nil }
        return metadata.shots
            .compactMap { shot -> (ShotMetadata, String)? in
                guard shot.sessionID == metadata.sessionID else { return nil }
                guard let matchBy = matchKind(
                    shot, observation: observation, observationShotIDs: observationShotIDs
                ) else { return nil }
                return (shot, matchBy)
            }
            .sorted { lhs, rhs in
                LocalConflictRules.currentIssueShotSortPrecedes(
                    lhs.0, rhs.0, linkedShotID: observation.linkedShotID
                )
            }
            .first
    }

    private func matchKind(
        _ shot: ShotMetadata,
        observation: Observation,
        observationShotIDs: Set<UUID>
    ) -> String? {
        if let issueID = shot.issueID, issueID == observation.id {
            return "issueID"
        }
        if observationShotIDs.contains(shot.shotID) {
            return "shotID"
        }
        return nil
    }
}
