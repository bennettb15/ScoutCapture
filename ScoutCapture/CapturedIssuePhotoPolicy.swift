import Foundation

struct CapturedIssuePhotoPolicy {
    func localIdentifier(
        for observation: Observation,
        currentSessionID: UUID?
    ) -> String? {
        guard let currentSessionID,
              observation.updatedInSessionID == currentSessionID ||
                observation.resolvedInSessionID == currentSessionID,
              let linkedShotID = observation.linkedShotID else {
            return nil
        }
        let path = observation.shots
            .first(where: { $0.id == linkedShotID })?
            .imageLocalIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return path.isEmpty ? nil : path
    }
}
