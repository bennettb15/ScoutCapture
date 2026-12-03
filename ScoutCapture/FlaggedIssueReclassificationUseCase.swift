import Foundation

struct FlaggedIssueReclassificationUseCase {
    let issueStore: any FlaggedIssueEditStoring
    let angleReader: any FlaggedAngleMetadataReading
    let shotStore: any ShotLocationMetadataStoring

    @discardableResult
    func reclassify(
        propertyID: UUID,
        sessionID: UUID,
        issueID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        now: Date = Date()
    ) throws -> Bool {
        guard let location = FlaggedIssueReclassificationPolicy.normalizedLocation(
            building: building, elevation: elevation, detailType: detailType
        ) else { return false }
        let observations = try issueStore.loadObservations(propertyID: propertyID)
        guard let current = observations.first(where: { $0.id == issueID }) else { return false }

        let linkedShotID = current.linkedShotID ?? current.shots.last?.id
        let angleIndex = FlaggedAngleSelectionUseCase(reader: angleReader).nextAvailableAngle(
            propertyID: propertyID,
            currentSessionID: sessionID,
            building: location.building,
            elevation: location.elevation,
            detailType: location.detailType,
            excludingShotID: linkedShotID
        )
        guard let result = FlaggedIssueReclassificationPolicy.reclassify(
            current,
            building: location.building,
            elevation: location.elevation,
            detailType: location.detailType,
            angleIndex: angleIndex,
            sessionID: sessionID,
            now: now
        ) else { return false }

        _ = try issueStore.saveObservation(result.observation)
        if let shotID = result.shotID {
            _ = ShotLocationReclassificationUseCase(store: shotStore).apply(
                propertyID: propertyID,
                shotID: shotID,
                building: result.building,
                elevation: result.elevation,
                detailType: result.detailType,
                angleIndex: result.angleIndex,
                isGuided: false,
                issueID: issueID,
                issueStatus: result.observation.status.issueStatusValue,
                captureKind: "reclassified"
            )
        }
        return true
    }
}
