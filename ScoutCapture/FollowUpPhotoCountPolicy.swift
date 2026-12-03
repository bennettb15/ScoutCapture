import Foundation

enum FollowUpPhotoCountPolicy {
    static func retakenCount(
        shots: [ShotMetadata],
        guidedReplacementShotIDs: Set<UUID>,
        priorFlaggedIssueIDs: Set<UUID>,
        priorGuidedShotKeys: Set<String>
    ) -> Int {
        shots.filter { shot in
            shot.captureKind?.lowercased() == "retake" ||
                guidedReplacementShotIDs.contains(shot.shotID) ||
                shot.issueID.map(priorFlaggedIssueIDs.contains) == true ||
                (shot.isGuided && !shot.isFlagged && shot.issueID == nil &&
                 priorGuidedShotKeys.contains(
                    shot.shotKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                 ))
        }.count
    }
}
