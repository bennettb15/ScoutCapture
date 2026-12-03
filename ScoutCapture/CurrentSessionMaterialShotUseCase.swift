import Foundation

protocol CurrentSessionMaterialFileChecking {
    func cameraSessionRelativeFileURL(
        propertyID: UUID,
        sessionID: UUID,
        relativePath: String
    ) -> URL?
}

struct CurrentSessionMaterialShotUseCase {
    let files: any CurrentSessionMaterialFileChecking

    func shotIDs(
        propertyID: UUID,
        sessionID: UUID?,
        shots: [ShotMetadata]?
    ) -> Set<UUID> {
        guard let sessionID, let shots else { return [] }
        return Set(shots.compactMap { shot -> UUID? in
            guard shot.sessionID == sessionID else { return nil }
            let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !relativePath.isEmpty,
                  files.cameraSessionRelativeFileURL(
                    propertyID: propertyID,
                    sessionID: sessionID,
                    relativePath: relativePath
                  ) != nil else {
                return nil
            }
            return shot.shotID
        })
    }
}
