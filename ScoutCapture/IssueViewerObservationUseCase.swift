import Foundation

struct IssueViewerObservationUseCase {
    let reader: any FlaggedReferenceObservationReading

    func find(propertyID: UUID, issueID: UUID) -> Observation? {
        reader.localObservations(propertyID: propertyID)
            .first(where: { $0.id == issueID })
    }
}
