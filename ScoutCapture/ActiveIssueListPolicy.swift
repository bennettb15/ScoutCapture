import Foundation

struct ActiveIssueListSnapshot {
    let active: [Observation]
    let resolutionRequired: [Observation]
    let carryoverCount: Int
}

struct ActiveIssueListPolicy {
    func snapshot(
        from observations: [Observation],
        currentSessionID: UUID?,
        currentSessionStart: Date?,
        portalReconciliationInProgress: Bool
    ) -> ActiveIssueListSnapshot {
        let active = observations
            .filter {
                shouldShowInActiveIssues(
                    $0,
                    currentSessionID: currentSessionID,
                    currentSessionStart: currentSessionStart,
                    portalReconciliationInProgress: portalReconciliationInProgress
                )
            }
            .sorted(by: precedes)
        let resolutionRequired = observations
            .filter { $0.status == .resolutionRequired }
            .sorted(by: precedes)
        let carryoverCount: Int
        if let currentSessionID, let currentSessionStart {
            carryoverCount = observations.filter {
                $0.status == .active &&
                $0.createdAt < currentSessionStart &&
                $0.updatedInSessionID != currentSessionID
            }.count
        } else {
            carryoverCount = 0
        }
        return ActiveIssueListSnapshot(
            active: active,
            resolutionRequired: resolutionRequired,
            carryoverCount: carryoverCount
        )
    }

    private func shouldShowInActiveIssues(
        _ observation: Observation,
        currentSessionID: UUID?,
        currentSessionStart: Date?,
        portalReconciliationInProgress: Bool
    ) -> Bool {
        if observation.status == .active {
            guard !shouldTemporarilyHideCarryover(
                observation,
                currentSessionID: currentSessionID,
                currentSessionStart: currentSessionStart,
                portalReconciliationInProgress: portalReconciliationInProgress
            ) else { return false }
            return true
        }
        if observation.status == .resolved,
           let currentSessionID,
           observation.resolvedInSessionID == currentSessionID {
            if observation.historyEvents.contains(where: { event in
                event.sessionID == currentSessionID &&
                event.kind == .resolved &&
                event.beforeValue == Observation.Status.resolutionRequired.issueStatusValue
            }) {
                return false
            }
            return true
        }
        return false
    }

    private func shouldTemporarilyHideCarryover(
        _ observation: Observation,
        currentSessionID: UUID?,
        currentSessionStart: Date?,
        portalReconciliationInProgress: Bool
    ) -> Bool {
        guard portalReconciliationInProgress, let currentSessionStart else { return false }
        if observation.createdAt >= currentSessionStart { return false }
        if let currentSessionID, observation.updatedInSessionID == currentSessionID {
            return false
        }
        return true
    }

    private func precedes(_ lhs: Observation, _ rhs: Observation) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt < rhs.updatedAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
