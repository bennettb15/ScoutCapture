import Foundation

enum FlaggedFollowUpUpdateOutcome {
    case missing
    case resolutionRequired
    case saved(Observation)
}

struct FlaggedFollowUpUpdateUseCase {
    let reader: any CapturedIssueObservationReading
    let store: any FlaggedObservationFollowUpStoring

    func execute(
        propertyID: UUID,
        targetID: UUID,
        shot: Shot,
        sessionID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        defaultPriority: String,
        trade: String,
        isRetake: Bool
    ) throws -> FlaggedFollowUpUpdateOutcome {
        let observations = try reader.cameraObservations(propertyID: propertyID)
        guard let existing = observations.first(where: { $0.id == targetID }) else {
            return .missing
        }
        guard existing.status != .resolutionRequired else {
            return .resolutionRequired
        }
        let updated = FlaggedFollowUpUpdatePolicy().updatedObservation(
            from: existing,
            shot: shot,
            sessionID: sessionID,
            building: building,
            elevation: elevation,
            detailType: detailType,
            defaultPriority: defaultPriority,
            defaultTrade: trade,
            isRetake: isRetake
        )
        _ = try FlaggedObservationFollowUpUseCase(store: store).persist(
            updated,
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shot.id,
            trade: trade,
            isRetake: isRetake,
            syncReason: "flagged_issue_updated"
        )
        return .saved(updated)
    }
}
