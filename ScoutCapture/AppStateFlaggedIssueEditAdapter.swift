import Foundation

extension AppState: FlaggedIssueEditStoring {
    func loadObservations(propertyID: UUID) throws -> [Observation] {
        try cameraObservations(propertyID: propertyID)
    }
}
