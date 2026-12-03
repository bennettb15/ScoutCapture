import Foundation

protocol CapturedIssueObservationReading {
    func cameraObservations(propertyID: UUID) throws -> [Observation]
}

struct CapturedIssueObservationUseCase {
    let reader: any CapturedIssueObservationReading

    func observation(
        propertyID: UUID,
        shotID: UUID,
        armedObservationID: UUID?
    ) -> Observation? {
        guard let observations = try? reader.cameraObservations(propertyID: propertyID) else {
            return nil
        }
        return observations.first { observation in
            observation.id == armedObservationID ||
                observation.linkedShotID == shotID ||
                observation.shots.contains { $0.id == shotID }
        }
    }
}
