import Foundation

struct GalleryBaselineFlaggedKeysUseCase {
    let reader: any CapturedIssueObservationReading

    func keys(propertyID: UUID, baselineSessionID: UUID?) -> Set<String> {
        guard let baselineSessionID,
              let observations = try? reader.cameraObservations(propertyID: propertyID) else {
            return []
        }
        return Set(observations.compactMap { observation in
            guard observation.sessionID == baselineSessionID else { return nil }
            return GalleryChecklistKey.make(
                building: observation.building,
                elevation: observation.targetElevation,
                detailType: observation.detailType,
                angleIndex: 1
            )
        })
    }
}
