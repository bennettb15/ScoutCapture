import Foundation

struct FastLanePreviousGalleryItem {
    let shot: ShotMetadata
    let asset: ReportAsset
}

struct FastLanePreviousGalleryHydrationRequest: Hashable {
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID
    let relativePath: String
}

struct FastLanePreviousGallerySnapshot {
    let sessionID: UUID?
    let items: [FastLanePreviousGalleryItem]
    let hydrationRequests: [FastLanePreviousGalleryHydrationRequest]
}

/// Supplies the last completed session's gallery from a replaceable source.
protocol FastLanePreviousGalleryReading {
    func selectSession(
        context: ActiveCaptureContext,
        sessions: [Session],
        lastExportedSessionID: UUID?
    ) -> Session?

    func load(
        context: ActiveCaptureContext,
        session: Session?,
        observations: [Observation],
        activeGuidedShotIDs: Set<UUID>
    ) -> FastLanePreviousGallerySnapshot
}

struct LocalFastLanePreviousGalleryReader: FastLanePreviousGalleryReading {
    let localStore: LocalStore

    func selectSession(
        context: ActiveCaptureContext,
        sessions: [Session],
        lastExportedSessionID: UUID?
    ) -> Session? {
        let completed = sessions
            .filter {
                $0.propertyID == context.propertyID &&
                $0.id != context.sessionID &&
                $0.status == .completed &&
                $0.deletedAt == nil
            }
            .sorted { lhs, rhs in
                let left = lhs.endedAt ?? lhs.startedAt
                let right = rhs.endedAt ?? rhs.startedAt
                if left != right { return left > right }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        if let lastExportedSessionID {
            // Do not fall back to an older session while the latest export is
            // still arriving from another device.
            return completed.first { $0.id == lastExportedSessionID }
        }
        return completed.first
    }

    func load(
        context: ActiveCaptureContext,
        session: Session?,
        observations: [Observation],
        activeGuidedShotIDs: Set<UUID>
    ) -> FastLanePreviousGallerySnapshot {
        guard let session else {
            return FastLanePreviousGallerySnapshot(sessionID: nil, items: [], hydrationRequests: [])
        }
        guard let metadata = try? localStore.loadSessionMetadata(
            propertyID: context.propertyID,
            sessionID: session.id
        ) else {
            return FastLanePreviousGallerySnapshot(sessionID: session.id, items: [], hydrationRequests: [])
        }
        let observationByIssueID = observations.reduce(into: [UUID: Observation]()) { result, observation in
            result[observation.id] = observation
        }
        let issueStatusByID = metadata.issues.reduce(into: [UUID: Observation.Status]()) { result, issue in
            result[issue.issueID] = Observation.Status.status(from: issue.issueStatus)
        }
        let sessionRoot = localStore.sessionFolderURL(propertyID: context.propertyID, sessionID: session.id)
        let sameSessionShotIDs = Set(metadata.shots.filter { $0.sessionID == session.id }.map(\.shotID))
        var requests = Set<FastLanePreviousGalleryHydrationRequest>()
        let items = metadata.shots
            .filter { $0.shouldAppearInDefaultGallery && $0.sessionID == session.id }
            .filter { shot in
                // Older drafts may have left this session's rejected retakes
                // visible. A replacement in another completed session remains
                // part of this session's history.
                shot.supersededByShotID.map(sameSessionShotIDs.contains) != true
            }
            .filter { context.sessionType != .punchlistVisit || $0.isFlagged || $0.issueID != nil }
            .filter {
                isRelevant(
                    $0,
                    fullDocumentationMode: context.fullDocumentationMode,
                    issueStatusByID: issueStatusByID,
                    observationByIssueID: observationByIssueID,
                    activeGuidedShotIDs: activeGuidedShotIDs
                )
            }
            .sorted {
                if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
                return $0.shotID.uuidString < $1.shotID.uuidString
            }
            .compactMap { shot -> FastLanePreviousGalleryItem? in
                let candidates = relativePathCandidates(for: shot)
                guard let primaryRelative = candidates.first else { return nil }
                let cacheURL = StorageRoot.galleryMediaCacheURL(
                    propertyID: context.propertyID,
                    sessionID: session.id,
                    shotID: shot.shotID,
                    filename: shot.originalFilename
                )
                let existingURL = candidates.compactMap { relative -> URL? in
                    if let resolved = localStore.resolveSessionRelativeFileURL(
                        propertyID: context.propertyID,
                        sessionID: session.id,
                        relativePath: relative
                    ), isReadableImage(resolved) {
                        return resolved
                    }
                    let candidate = sessionRoot.appendingPathComponent(relative, isDirectory: false)
                    return isReadableImage(candidate) ? candidate : nil
                }.first ?? (isReadableImage(cacheURL) ? cacheURL : nil)
                if existingURL == nil {
                    requests.insert(FastLanePreviousGalleryHydrationRequest(
                        propertyID: context.propertyID,
                        sessionID: session.id,
                        shotID: shot.shotID,
                        relativePath: primaryRelative
                    ))
                }
                let url = existingURL ?? cacheURL
                let filename = shot.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
                return FastLanePreviousGalleryItem(
                    shot: shot,
                    asset: ReportAsset(
                        localIdentifier: url.path,
                        fileURL: url,
                        creationDate: shot.createdAt,
                        pixelWidth: 0,
                        pixelHeight: 0,
                        originalFilename: filename.isEmpty ? url.lastPathComponent : filename
                    )
                )
            }
        return FastLanePreviousGallerySnapshot(
            sessionID: session.id,
            items: items,
            hydrationRequests: Array(requests)
        )
    }

    private func isRelevant(
        _ shot: ShotMetadata,
        fullDocumentationMode: FullDocumentationMode?,
        issueStatusByID: [UUID: Observation.Status],
        observationByIssueID: [UUID: Observation],
        activeGuidedShotIDs: Set<UUID>
    ) -> Bool {
        if shot.isFlagged || shot.issueID != nil {
            let shotStatus = Observation.Status.status(from: shot.issueStatus)
            let issueStatus = shot.issueID.flatMap { issueStatusByID[$0] }
            let observationStatus = shot.issueID.flatMap { observationByIssueID[$0]?.status }
            let status = issueStatus ?? observationStatus ?? shotStatus
            let captureKind = (shot.captureKind ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "-", with: "_")
                .lowercased()
            return status == .active && captureKind != "resolved_capture"
        }
        // A completed Follow-Up can add new Guided angles that the next
        // session has not captured yet. Keep its photos in Previous even when
        // the current checklist no longer carries their shot IDs.
        return shot.isGuided && (
            fullDocumentationMode == .followUp || activeGuidedShotIDs.contains(shot.shotID)
        )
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

    private func isReadableImage(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [
            .isRegularFileKey, .fileSizeKey, .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]), values.isRegularFile == true, (values.fileSize ?? 0) > 0 else {
            return false
        }
        if values.isUbiquitousItem == true,
           values.ubiquitousItemDownloadingStatus != .current {
            return false
        }
        return true
    }
}
