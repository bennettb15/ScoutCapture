import Foundation

struct GuidedChecklistVisibilityPolicy {
    func visible(
        from guidedShots: [GuidedShot],
        activeFlaggedObservations: [Observation],
        suppressionEvidence: LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence
    ) -> [GuidedShot] {
        let activeRows = guidedShots.filter { !$0.isRetired && $0.status != .retired }
        return LocalConflictRules.suppressGuidedShotsRepresentedByActiveFlaggedObservations(
            activeRows,
            observations: activeFlaggedObservations,
            evidence: suppressionEvidence
        )
    }

    func persistable(
        from guidedShots: [GuidedShot],
        activeFlaggedObservations: [Observation],
        suppressionEvidence: LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence
    ) -> [GuidedShot] {
        let retainedRetired = guidedShots.filter { $0.isRetired || $0.status == .retired }
        let visibleActive = visible(
            from: guidedShots,
            activeFlaggedObservations: activeFlaggedObservations,
            suppressionEvidence: suppressionEvidence
        )
        return GuidedAnglePolicy.normalizedWithStableAngles(retainedRetired + visibleActive)
    }
}
