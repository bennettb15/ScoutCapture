import Foundation

struct ResolutionRequiredCapturePolicy {
    func updatedObservation(
        from existing: Observation,
        shot: Shot,
        sessionID: UUID,
        photoReference: String?,
        resolvedAt: Date = Date()
    ) -> Observation {
        var updated = existing
        updated.status = .resolved
        updated.linkedShotID = shot.id
        if let index = updated.shots.firstIndex(where: { $0.id == shot.id }) {
            updated.shots[index] = shot
        } else {
            updated.shots.append(shot)
        }
        updated.resolutionPhotoRef = photoReference
        updated.resolutionStatement = "Condition no longer visibly present at time of documentation."
        updated.updatedInSessionID = sessionID
        updated.resolvedInSessionID = sessionID
        updated.historyEvents.append(ObservationHistoryEvent(
            timestamp: shot.capturedAt,
            sessionID: sessionID,
            kind: .captured,
            shotID: shot.id
        ))
        updated.historyEvents.append(ObservationHistoryEvent(
            timestamp: resolvedAt,
            sessionID: sessionID,
            kind: .resolved,
            beforeValue: existing.status.issueStatusValue,
            afterValue: Observation.Status.resolved.issueStatusValue,
            field: "status",
            shotID: shot.id
        ))
        updated.historyEvents.sort { $0.timestamp < $1.timestamp }
        return updated
    }
}
