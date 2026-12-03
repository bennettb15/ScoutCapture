import Foundation

/// Reads the saved shots needed by the camera's core elevation checklist.
protocol FastLaneCoreChecklistReading: Sendable {
    func rows(
        metadataURL: URL,
        storageRoot: URL,
        propertyID: UUID,
        sessionID: UUID,
        building: String,
        elevation: String
    ) -> [ElevationChecklistRow]
}

struct FastLaneCoreChecklistReader: FastLaneCoreChecklistReading {
    let draftReader: any FastRuntimeDraftResumeReading
    let fileExists: @Sendable (String) -> Bool

    init(
        draftReader: any FastRuntimeDraftResumeReading,
        fileExists: @escaping @Sendable (String) -> Bool = ReportAssetPathResolver.fileExists(atPath:)
    ) {
        self.draftReader = draftReader
        self.fileExists = fileExists
    }

    func rows(
        metadataURL: URL,
        storageRoot: URL,
        propertyID: UUID,
        sessionID: UUID,
        building: String,
        elevation: String
    ) -> [ElevationChecklistRow] {
        let captures = draftReader.loadShots(at: metadataURL).compactMap { shot -> ElevationChecklistCapture? in
            guard shot.sessionID == sessionID,
                  shot.propertyID == propertyID,
                  let metadata = shot.metadataContext,
                  !shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  fileExists(storageRoot.appendingPathComponent(shot.originalRelativePath).path) else { return nil }
            return ElevationChecklistCapture(
                shotID: shot.id, building: metadata.building, elevation: metadata.elevation,
                detailType: metadata.detailType, angleIndex: metadata.angleIndex
            )
        }
        return ElevationChecklist.rows(captures: captures, building: building, elevation: elevation)
    }
}
