import Foundation

/// Persists a reopened issue and its linked session metadata in their existing order.
protocol ObservationReopenPersisting {
    func reopen(
        propertyID: UUID, sessionID: UUID, observationID: UUID,
        historyEvent: ObservationHistoryEvent
    ) throws -> Observation
}

struct LocalObservationReopenStore: ObservationReopenPersisting {
    let store: LocalStore

    func reopen(
        propertyID: UUID, sessionID: UUID, observationID: UUID,
        historyEvent: ObservationHistoryEvent
    ) throws -> Observation {
        let observations = try store.fetchObservations(propertyID: propertyID)
        guard let existing = observations.first(where: { $0.id == observationID }) else {
            throw NSError(
                domain: "ScoutCapture.Reopen", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Issue no longer exists locally."]
            )
        }
        var updated = existing
        updated.status = .active
        updated.resolvedInSessionID = nil
        updated.updatedInSessionID = sessionID
        updated.historyEvents.append(historyEvent)
        updated.historyEvents.sort { $0.timestamp < $1.timestamp }

        let persisted = try store.updateObservation(updated)
        if let shotID = persisted.linkedShotID {
            _ = try store.syncFlaggedObservationUpdateToSessionMetadata(
                propertyID: propertyID, sessionID: sessionID,
                observation: persisted, shotID: shotID,
                trade: persisted.trade, activeCaptureKind: "follow_up_capture"
            )
        }
        return persisted
    }
}
