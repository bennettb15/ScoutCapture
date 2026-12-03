import Foundation

struct FlaggedReferenceProgressSnapshot {
    let referenceIDs: Set<UUID>
    let updatedIDs: Set<UUID>

    var pendingCount: Int { referenceIDs.subtracting(updatedIDs).count }
}

struct FlaggedReferenceProgressPolicy {
    func snapshot(
        from observations: [Observation],
        currentSessionID: UUID,
        currentSessionStart: Date
    ) -> FlaggedReferenceProgressSnapshot {
        let referenceIDs = Set(observations.compactMap { observation -> UUID? in
            guard observation.createdAt < currentSessionStart else { return nil }
            if observation.status == .active || observation.status == .resolutionRequired ||
                observation.updatedInSessionID == currentSessionID ||
                observation.resolvedInSessionID == currentSessionID {
                return observation.id
            }
            return nil
        })
        let updatedIDs = Set(observations.compactMap { observation -> UUID? in
            guard referenceIDs.contains(observation.id) else { return nil }
            if observation.resolvedInSessionID == currentSessionID {
                return observation.id
            }
            let capturedInSession = observation.historyEvents.contains { event in
                event.sessionID == currentSessionID &&
                (event.kind == .captured || event.kind == .retake)
            }
            return capturedInSession ? observation.id : nil
        })
        return FlaggedReferenceProgressSnapshot(
            referenceIDs: referenceIDs,
            updatedIDs: updatedIDs
        )
    }
}
