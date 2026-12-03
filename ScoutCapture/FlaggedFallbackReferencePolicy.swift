import Foundation

struct FlaggedFallbackReferencePolicy {
    func thumbnailPath(
        for observation: Observation,
        fileExists: (String) -> Bool
    ) -> String? {
        let shot = observation.linkedShotID.flatMap { linkedID in
            observation.shots.first(where: { $0.id == linkedID })
        } ?? observation.shots.sorted { $0.capturedAt > $1.capturedAt }.first
        return availablePath(shot?.imageLocalIdentifier, fileExists: fileExists)
    }

    func issueReferencePath(
        for observation: Observation,
        currentSessionID: UUID?,
        currentSessionShotIDs: Set<UUID>,
        fileExists: (String) -> Bool
    ) -> String? {
        let shot = observation.shots
            .filter { shot in
                guard let currentSessionID else { return true }
                guard observation.updatedInSessionID == currentSessionID ||
                        observation.resolvedInSessionID == currentSessionID else {
                    return true
                }
                return !currentSessionShotIDs.contains(shot.id)
            }
            .sorted { $0.capturedAt < $1.capturedAt }
            .first
        return availablePath(shot?.imageLocalIdentifier, fileExists: fileExists)
    }

    private func availablePath(
        _ rawPath: String?,
        fileExists: (String) -> Bool
    ) -> String? {
        let path = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !path.isEmpty && fileExists(path) ? path : nil
    }
}
