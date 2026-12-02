import Foundation

/// Chooses historical Guided and Active Issue images without making the camera
/// view read completed-session metadata or decide reference precedence.
struct FastLaneHistoricalReferenceSources {
    let sessions: any SessionCatalogReading
    let metadata: any SessionMetadataReading
    let files: any SessionFileLocating
}

protocol FastLaneHistoricalReferenceResolving {
    func guidedPath(
        for shot: GuidedShot,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources,
        resolveLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> String?

    func historicalGuidedPath(
        for shot: GuidedShot,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources
    ) -> String?

    func observationPath(
        for observation: Observation,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources,
        resolveLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> String?
}

struct LocalFastLaneHistoricalReferenceResolver: FastLaneHistoricalReferenceResolving {
    var fileManager: FileManager = .default

    func guidedPath(
        for shot: GuidedShot,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources,
        resolveLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> String? {
        let storedPaths = [shot.referenceImagePath, shot.referenceImageLocalIdentifier]
            .compactMap(trimmedNonEmpty)
        let stored = storedPaths
            .compactMap(resolveLocalPath)
            .first { !belongsToCurrentSession($0) }
        // A named replacement reference may still be downloading. Do not show
        // an older cached photo in its place while that happens.
        if !storedPaths.isEmpty { return stored }
        return historicalGuidedPath(
            for: shot,
            propertyID: propertyID,
            currentSessionID: currentSessionID,
            sources: sources
        )
    }

    func historicalGuidedPath(
        for shot: GuidedShot,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources
    ) -> String? {
        let building = normalized(shot.building)
        let elevation = normalized(CanonicalElevation.normalize(shot.targetElevation ?? "") ?? shot.targetElevation)
        let detail = normalized(shot.detailType)
        let angle = max(1, shot.angleIndex ?? 1)
        guard !building.isEmpty, !elevation.isEmpty, !detail.isEmpty else { return nil }

        let sessions = ((try? sources.sessions.fetchSessions(propertyID: propertyID)) ?? [])
            .filter { $0.id != currentSessionID && $0.status == .completed && $0.deletedAt == nil }
            .sorted { lhs, rhs in
                let left = lhs.endedAt ?? lhs.startedAt
                let right = rhs.endedAt ?? rhs.startedAt
                return left > right
            }

        for session in sessions {
            guard let metadata = try? sources.metadata.loadSessionMetadata(
                propertyID: propertyID,
                sessionID: session.id
            ) else { continue }
            let sessionRoot = sources.files.sessionFolderURL(propertyID: propertyID, sessionID: session.id)
            let match = metadata.shots
                .filter { $0.isGuided && $0.issueID == nil }
                .filter { candidate in
                    normalized(candidate.building) == building &&
                    normalized(CanonicalElevation.normalize(candidate.elevation) ?? candidate.elevation) == elevation &&
                    normalized(candidate.detailType) == detail &&
                    max(1, candidate.angleIndex) == angle
                }
                .sorted {
                    if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
                    return $0.shotID.uuidString < $1.shotID.uuidString
                }
                .first
            guard let match else { continue }
            for relative in relativePathCandidates(for: match) {
                if let resolved = sources.files.resolveSessionRelativeFileURL(
                    propertyID: propertyID,
                    sessionID: session.id,
                    relativePath: relative
                ) {
                    return resolved.path
                }
                let candidate = sessionRoot.appendingPathComponent(relative, isDirectory: false)
                if fileManager.fileExists(atPath: candidate.path) { return candidate.path }
            }
        }
        return nil
    }

    func observationPath(
        for observation: Observation,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneHistoricalReferenceSources,
        resolveLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> String? {
        if let latest = observation.shots
            .sorted(by: { lhs, rhs in
                if lhs.capturedAt != rhs.capturedAt { return lhs.capturedAt > rhs.capturedAt }
                return lhs.id.uuidString < rhs.id.uuidString
            })
            .compactMap({ resolveLocalPath($0.imageLocalIdentifier) })
            .first(where: { !belongsToCurrentSession($0) }) {
            return latest
        }
        if let resolution = resolveLocalPath(observation.resolutionPhotoRef),
           !belongsToCurrentSession(resolution) {
            return resolution
        }
        return observation.guidedShots.compactMap { shot in
            guidedPath(
                for: shot,
                propertyID: propertyID,
                currentSessionID: currentSessionID,
                sources: sources,
                resolveLocalPath: resolveLocalPath,
                belongsToCurrentSession: belongsToCurrentSession
            )
        }.first
    }

    private func relativePathCandidates(for shot: ShotMetadata) -> [String] {
        let relative = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !relative.isEmpty { return [relative] }
        let filename = shot.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty { return ["Originals/\(filename)"] }
        return [
            "Originals/\(OriginalPhotoFormat.defaultFilename(for: shot.shotID))",
            "Originals/\(OriginalPhotoFormat.legacyHEICFilename(for: shot.shotID))"
        ]
    }

    private func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func normalized(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
