import Foundation

struct CameraIssueLookupUseCase {
    let reader: any CapturedIssueObservationReading

    func find(propertyID: UUID, issueID: UUID) throws -> Observation? {
        try reader.cameraObservations(propertyID: propertyID)
            .first(where: { $0.id == issueID })
    }
}
