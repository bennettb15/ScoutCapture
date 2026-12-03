import Foundation

protocol FlaggedIssueEditStoring {
    func loadObservations(propertyID: UUID) throws -> [Observation]
    func saveObservation(_ observation: Observation) throws -> Observation
}

struct FlaggedIssueEditUseCase {
    let store: any FlaggedIssueEditStoring

    /// Reassigns the linked photo while preserving the existing photo history.
    func reassignLinkedPhoto(
        propertyID: UUID,
        sessionID: UUID,
        sourceID: UUID,
        targetID: UUID
    ) throws -> Bool {
        guard sourceID != targetID else { return false }
        var observations = try store.loadObservations(propertyID: propertyID)
        guard let sourceIndex = observations.firstIndex(where: { $0.id == sourceID }),
              let targetIndex = observations.firstIndex(where: { $0.id == targetID }),
              let linkedShotID = observations[sourceIndex].linkedShotID,
              let movedShot = observations[sourceIndex].shots.first(where: { $0.id == linkedShotID }) else {
            return false
        }

        if !observations[targetIndex].shots.contains(where: { $0.id == movedShot.id }) {
            observations[targetIndex].shots.append(movedShot)
        }
        observations[targetIndex].linkedShotID = movedShot.id
        observations[targetIndex].updatedInSessionID = sessionID

        let remainingSourceShots = observations[sourceIndex].shots.filter { $0.id != movedShot.id }
        observations[sourceIndex].linkedShotID = remainingSourceShots.last?.id
        observations[sourceIndex].updatedInSessionID = sessionID

        _ = try store.saveObservation(observations[targetIndex])
        _ = try store.saveObservation(observations[sourceIndex])
        return true
    }

    func updateDetailLabel(
        propertyID: UUID,
        sessionID: UUID,
        issueID: UUID,
        detailLabel: String
    ) throws -> Bool {
        let trimmed = detailLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let observations = try store.loadObservations(propertyID: propertyID)
        guard var updated = observations.first(where: { $0.id == issueID }) else { return false }

        updated.detailType = trimmed
        updated.updatedInSessionID = sessionID
        _ = try store.saveObservation(updated)
        return true
    }

    /// Updates issue photo history after a linked shot is retaken.
    func refreshLinkedPhoto(_ shot: Shot, propertyID: UUID) throws -> Bool {
        let observations = try store.loadObservations(propertyID: propertyID)
        var didUpdate = false
        for existing in observations {
            let hasLinkedShot = existing.linkedShotID == shot.id
            let hasShotInHistory = existing.shots.contains(where: { $0.id == shot.id })
            guard hasLinkedShot || hasShotInHistory else { continue }

            var updated = existing
            var replaced = false
            for index in updated.shots.indices where updated.shots[index].id == shot.id {
                updated.shots[index] = shot
                replaced = true
            }
            if hasLinkedShot && !replaced {
                updated.shots.append(shot)
            }
            _ = try store.saveObservation(updated)
            didUpdate = true
        }
        return didUpdate
    }
}
