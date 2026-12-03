import Foundation

enum CapturedFlaggedIssueFactory {
    static func make(
        propertyID: UUID,
        sessionID: UUID,
        shot: Shot,
        noteText: String,
        normalizedPriority: String,
        canonicalTrade: String,
        building: String,
        elevation: String,
        detailType: String,
        historyCaptureKind: ObservationHistoryEvent.Kind = .captured
    ) -> Observation? {
        guard !noteText.isEmpty, !normalizedPriority.isEmpty else { return nil }
        let reason = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        return Observation(
            propertyID: propertyID,
            sessionID: sessionID,
            statement: reason,
            status: .active,
            linkedShotID: shot.id,
            updatedInSessionID: sessionID,
            building: building,
            targetElevation: elevation,
            detailType: detailType,
            priority: normalizedPriority,
            trade: canonicalTrade,
            currentReason: reason,
            historyEvents: [
                ObservationHistoryEvent(
                    timestamp: shot.capturedAt,
                    sessionID: sessionID,
                    kind: .created,
                    afterValue: reason,
                    field: "reason",
                    shotID: shot.id
                ),
                ObservationHistoryEvent(
                    timestamp: shot.capturedAt,
                    sessionID: sessionID,
                    kind: historyCaptureKind,
                    shotID: shot.id
                )
            ],
            note: reason,
            shots: [shot]
        )
    }
}
