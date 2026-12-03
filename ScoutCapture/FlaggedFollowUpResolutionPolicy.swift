import Foundation

struct FlaggedFollowUpResolutionPolicy {
    func updatedObservation(
        from existing: Observation,
        shot: Shot,
        sessionID: UUID,
        photoReference: String?,
        defaultPriority: String,
        requiresReview: Bool,
        isRetake: Bool
    ) -> Observation {
        var updated = existing
        if updated.priority?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            updated.priority = defaultPriority
        }
        updated.linkedShotID = shot.id
        if let index = updated.shots.firstIndex(where: { $0.id == shot.id }) {
            updated.shots[index] = shot
        } else {
            updated.shots.append(shot)
        }
        updated.resolutionPhotoRef = photoReference ?? shot.imageLocalIdentifier
        updated.resolutionStatement = "Condition no longer visibly present at time of documentation."
        updated.historyEvents.append(ObservationHistoryEvent(
            timestamp: shot.capturedAt,
            sessionID: sessionID,
            kind: isRetake ? .retake : .captured,
            shotID: shot.id
        ))
        updated.historyEvents.sort { $0.timestamp < $1.timestamp }
        updated.recordFieldResolution(
            requiresReview: requiresReview,
            sessionID: sessionID,
            shotID: shot.id
        )
        return updated
    }
}
