import Foundation

struct FlaggedIssueReclassification {
    let observation: Observation
    let shotID: UUID?
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
}

enum FlaggedIssueReclassificationPolicy {
    static func normalizedLocation(
        building: String,
        elevation: String,
        detailType: String
    ) -> (building: String, elevation: String, detailType: String)? {
        let building = building.trimmingCharacters(in: .whitespacesAndNewlines)
        let elevation = (CanonicalElevation.normalize(elevation) ?? elevation)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let detailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !building.isEmpty, !elevation.isEmpty, !detailType.isEmpty else { return nil }
        return (building, elevation, detailType)
    }

    static func reclassify(
        _ observation: Observation,
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int,
        sessionID: UUID,
        now: Date = Date()
    ) -> FlaggedIssueReclassification? {
        guard let location = normalizedLocation(
            building: building, elevation: elevation, detailType: detailType
        ) else { return nil }

        var updated = observation
        let shotID = updated.linkedShotID ?? updated.shots.last?.id
        let before = contextValue(
            building: updated.building,
            elevation: updated.targetElevation,
            detailType: updated.detailType
        )
        updated.building = location.building
        updated.targetElevation = location.elevation
        updated.detailType = location.detailType
        updated.targetAngleIndex = angleIndex
        updated.updatedAt = now
        updated.updatedInSessionID = sessionID
        updated.historyEvents.append(ObservationHistoryEvent(
            timestamp: now,
            sessionID: sessionID,
            kind: .reclassified,
            beforeValue: before,
            afterValue: contextValue(
                building: location.building,
                elevation: location.elevation,
                detailType: location.detailType
            ),
            field: "location",
            shotID: shotID
        ))
        updated.historyEvents.sort { $0.timestamp < $1.timestamp }

        return FlaggedIssueReclassification(
            observation: updated,
            shotID: shotID,
            building: location.building,
            elevation: location.elevation,
            detailType: location.detailType,
            angleIndex: angleIndex
        )
    }

    private static func contextValue(
        building: String?,
        elevation: String?,
        detailType: String?
    ) -> String? {
        let value = CaptureContextLabel.concise(
            building: building, elevation: elevation, detailType: detailType
        )
        return value.isEmpty ? nil : value
    }
}
