import Foundation

enum FlaggedFollowUpResolutionOutcome {
    case missing
    case resolutionRequired
    case saved(Observation)
}

struct FlaggedFollowUpResolutionUseCase {
    let reader: any CapturedIssueObservationReading
    let store: any FlaggedObservationFollowUpStoring

    func execute(
        propertyID: UUID,
        targetID: UUID,
        shot: Shot,
        sessionID: UUID,
        photoReference: String?,
        defaultPriority: String,
        requiresReview: Bool,
        trade: String,
        isRetake: Bool
    ) throws -> FlaggedFollowUpResolutionOutcome {
        let observations = try reader.cameraObservations(propertyID: propertyID)
        guard let existing = observations.first(where: { $0.id == targetID }) else {
            return .missing
        }
        guard existing.status != .resolutionRequired else {
            return .resolutionRequired
        }
        let updated = FlaggedFollowUpResolutionPolicy().updatedObservation(
            from: existing,
            shot: shot,
            sessionID: sessionID,
            photoReference: photoReference,
            defaultPriority: defaultPriority,
            requiresReview: requiresReview,
            isRetake: isRetake
        )
        let persisted = try FlaggedObservationFollowUpUseCase(store: store).persist(
            updated,
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shot.id,
            trade: trade,
            isRetake: isRetake,
            syncReason: "flagged_issue_field_resolution"
        )
        return .saved(persisted)
    }
}
