import Foundation

extension AppState: CapturedFlaggedIssueStoring {
    func saveCapturedFlaggedIssue(_ observation: Observation) throws -> Observation {
        try cameraCreateObservation(observation)
    }
}
