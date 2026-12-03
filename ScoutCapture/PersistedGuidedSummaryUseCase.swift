import Foundation

protocol PersistedGuidedSummaryReading: CurrentSessionMaterialFileChecking {
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot]
}

struct PersistedGuidedSummary {
    let remaining: Int
    let metadataShotCount: Int
}

struct PersistedGuidedSummaryUseCase {
    let reader: any PersistedGuidedSummaryReading

    func summary(
        propertyID: UUID,
        sessionID: UUID,
        visibleRows: ([GuidedShot]) -> [GuidedShot],
        isSkipped: (GuidedShot) -> Bool,
        isCapturedInCurrentSession: (Shot?) -> Bool
    ) -> PersistedGuidedSummary {
        guard let metadata = try? reader.cameraSessionMetadata(
            propertyID: propertyID, sessionID: sessionID
        ) else {
            let rows = (try? reader.cameraGuidedShots(propertyID: propertyID)) ?? []
            let remaining = visibleRows(rows).filter {
                !isSkipped($0) && !isCapturedInCurrentSession($0.shot)
            }.count
            return PersistedGuidedSummary(remaining: remaining, metadataShotCount: 0)
        }

        let capturedKeys = Set(metadata.shots.compactMap { shot -> String? in
            guard shot.sessionID == sessionID else { return nil }
            let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !relativePath.isEmpty,
                  reader.cameraSessionRelativeFileURL(
                      propertyID: propertyID,
                      sessionID: sessionID,
                      relativePath: relativePath
                  ) != nil else { return nil }
            return shot.shotKey
        })
        let rows = (try? reader.cameraGuidedShots(propertyID: propertyID)) ?? []
        let remaining = visibleRows(rows).filter { row in
            if isSkipped(row) { return false }
            let key = ShotMetadata.makeShotKey(
                building: row.building ?? "",
                elevation: row.targetElevation ?? "",
                detailType: row.detailType ?? "",
                angleIndex: max(1, row.angleIndex ?? 1)
            )
            return !capturedKeys.contains(key)
        }.count
        return PersistedGuidedSummary(
            remaining: remaining, metadataShotCount: capturedKeys.count
        )
    }
}
