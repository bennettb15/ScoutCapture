import Foundation

struct SessionMaterialCaptureCountUseCase {
    let metadataReader: any SessionMetadataReading
    let fileLocator: any SessionFileLocating

    func count(for session: Session) -> Int {
        guard let metadata = try? metadataReader.loadSessionMetadataSnapshot(
            propertyID: session.propertyID, sessionID: session.id
        ) else { return 0 }

        return metadata.shots.filter { shot in
            guard shot.lifecycleState.isActiveForDefaultWorkflows else { return false }
            guard shot.createdAt >= session.startedAt else { return false }
            if let endedAt = session.endedAt, shot.createdAt > endedAt { return false }

            let captureKind = shot.captureKind?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if let captureKind,
               ["reference", "reclassified", "restored", "historical"].contains(captureKind) {
                return false
            }

            let originalRelative = shot.originalRelativePath
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !originalRelative.isEmpty else { return false }
            return fileLocator.resolveSessionRelativeFileURL(
                propertyID: session.propertyID,
                sessionID: session.id,
                relativePath: originalRelative
            ) != nil
        }.count
    }
}
