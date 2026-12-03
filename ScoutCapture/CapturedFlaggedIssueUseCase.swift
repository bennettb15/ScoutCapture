import Foundation

protocol CapturedFlaggedIssueStoring {
    func saveCapturedFlaggedIssue(_ observation: Observation) throws -> Observation
}

struct CapturedFlaggedIssueUseCase {
    let store: any CapturedFlaggedIssueStoring

    func create(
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
    ) throws -> Observation? {
        guard let issue = CapturedFlaggedIssueFactory.make(
            propertyID: propertyID,
            sessionID: sessionID,
            shot: shot,
            noteText: noteText,
            normalizedPriority: normalizedPriority,
            canonicalTrade: canonicalTrade,
            building: building,
            elevation: elevation,
            detailType: detailType,
            historyCaptureKind: historyCaptureKind
        ) else { return nil }
        return try store.saveCapturedFlaggedIssue(issue)
    }
}
