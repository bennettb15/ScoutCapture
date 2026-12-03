import Foundation

struct FlaggedFollowUpUpdatePolicy {
    func updatedObservation(
        from existing: Observation,
        shot: Shot,
        sessionID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        defaultPriority: String,
        defaultTrade: String,
        isRetake: Bool,
        reopenedAt: Date = Date()
    ) -> Observation {
        var updated = existing
        let wasResolved = updated.status == .resolved ||
            updated.resolvedInSessionID != nil ||
            (updated.resolutionPhotoRef?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
            (updated.resolutionStatement?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
        updated.status = .active
        updated.linkedShotID = shot.id
        if let index = updated.shots.firstIndex(where: { $0.id == shot.id }) {
            updated.shots[index] = shot
        } else {
            updated.shots.append(shot)
        }
        updated.updatedInSessionID = sessionID
        updated.resolvedInSessionID = nil
        updated.resolutionPhotoRef = nil
        updated.resolutionStatement = nil
        if updated.building?.isEmpty ?? true { updated.building = building }
        if updated.targetElevation?.isEmpty ?? true { updated.targetElevation = elevation }
        if updated.detailType?.isEmpty ?? true { updated.detailType = detailType }
        if updated.priority?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            updated.priority = defaultPriority
        }
        if updated.trade?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            updated.trade = defaultTrade.isEmpty ? nil : defaultTrade
        }
        updated.historyEvents.append(ObservationHistoryEvent(
            timestamp: shot.capturedAt,
            sessionID: sessionID,
            kind: isRetake ? .retake : .captured,
            shotID: shot.id
        ))
        if wasResolved {
            updated.historyEvents.append(ObservationHistoryEvent(
                timestamp: reopenedAt,
                sessionID: sessionID,
                kind: .reopened,
                beforeValue: "resolved",
                afterValue: "active",
                field: "status",
                shotID: shot.id
            ))
        }
        updated.historyEvents.sort { $0.timestamp < $1.timestamp }
        if let capturedReason = shot.note {
            updated.updateCurrentReason(capturedReason, sessionID: sessionID)
        }
        updated.updateHistory.append(ObservationUpdateEntry(
            kind: .followUpCapture,
            shotID: shot.id
        ))
        return updated
    }
}
