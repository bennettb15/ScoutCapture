import Foundation

struct ResolutionRequiredCaptureUseCase {
    let reader: any CapturedIssueObservationReading
    let store: any FlaggedObservationFollowUpStoring

    func confirm(
        propertyID: UUID,
        issueID: UUID,
        shot: Shot,
        sessionID: UUID,
        photoReference: String?,
        trade: String
    ) throws -> Observation? {
        guard let existing = try CameraIssueLookupUseCase(reader: reader).find(
            propertyID: propertyID,
            issueID: issueID
        ) else { return nil }
        let updated = ResolutionRequiredCapturePolicy().updatedObservation(
            from: existing,
            shot: shot,
            sessionID: sessionID,
            photoReference: photoReference
        )
        return try FlaggedObservationFollowUpUseCase(store: store).persist(
            updated,
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shot.id,
            trade: trade,
            isRetake: false,
            syncReason: "flagged_issue_resolved"
        )
    }
}
