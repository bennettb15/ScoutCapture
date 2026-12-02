import Foundation

struct FastLaneCurrentGalleryItem {
    let shot: AppState.FastRuntimePrototypeShotRecord
    let asset: ReportAsset
}

struct FastLaneCurrentGallerySnapshot {
    let shots: [AppState.FastRuntimePrototypeShotRecord]
    let items: [FastLaneCurrentGalleryItem]
}

/// Supplies the open session's gallery without coupling the camera view to
/// the draft index format or local photo lookup strategy.
protocol FastLaneCurrentGalleryReading {
    func load(
        context: ActiveCaptureContext,
        storageRoot: URL
    ) -> FastLaneCurrentGallerySnapshot
}

struct LocalFastLaneCurrentGalleryReader: FastLaneCurrentGalleryReading {
    let localStore: LocalStore
    var fileManager: FileManager = .default

    func load(
        context: ActiveCaptureContext,
        storageRoot: URL
    ) -> FastLaneCurrentGallerySnapshot {
        let metadataURL = storageRoot
            .appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("fast-lane-shots.json", isDirectory: false)
        guard let data = try? Data(contentsOf: metadataURL) else {
            return FastLaneCurrentGallerySnapshot(shots: [], items: [])
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let records = try? decoder.decode(
            [AppState.FastRuntimePrototypeShotRecord].self, from: data
        ) else {
            return FastLaneCurrentGallerySnapshot(shots: [], items: [])
        }
        let shots = records
            .filter { $0.sessionID == context.sessionID && $0.propertyID == context.propertyID }
            .filter { context.sessionType != .punchlistVisit || $0.metadataContext?.issueID != nil }
            .sorted {
                if $0.capturedAt != $1.capturedAt { return $0.capturedAt < $1.capturedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
        let items = shots.compactMap { shot -> FastLaneCurrentGalleryItem? in
            guard let path = resolvedLocalPath(for: shot, storageRoot: storageRoot),
                  fileManager.fileExists(atPath: path) else { return nil }
            let url = URL(fileURLWithPath: path, isDirectory: false)
            return FastLaneCurrentGalleryItem(
                shot: shot,
                asset: ReportAsset(
                    localIdentifier: url.path,
                    fileURL: url,
                    creationDate: shot.capturedAt,
                    pixelWidth: 0,
                    pixelHeight: 0,
                    originalFilename: url.lastPathComponent
                )
            )
        }
        return FastLaneCurrentGallerySnapshot(shots: shots, items: items)
    }

    private func resolvedLocalPath(
        for shot: AppState.FastRuntimePrototypeShotRecord,
        storageRoot: URL
    ) -> String? {
        let direct = shot.localFilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !direct.isEmpty, fileManager.fileExists(atPath: direct) { return direct }

        let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let galleryCacheURL = StorageRoot.galleryMediaCacheURL(
            propertyID: shot.propertyID,
            sessionID: shot.sessionID,
            shotID: shot.id,
            filename: relativePath
        )
        if readableCacheFile(galleryCacheURL) { return galleryCacheURL.path }
        if let resolved = localStore.resolveSessionRelativeFileURL(
            propertyID: shot.propertyID,
            sessionID: shot.sessionID,
            relativePath: relativePath
        ) {
            return resolved.path
        }
        let relativeURL = storageRoot.appendingPathComponent(relativePath, isDirectory: false)
        if fileManager.fileExists(atPath: relativeURL.path) { return relativeURL.path }
        let filename = URL(fileURLWithPath: relativePath.isEmpty ? direct : relativePath)
            .lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty {
            let original = localStore.originalsFolderURL(
                propertyID: shot.propertyID, sessionID: shot.sessionID
            ).appendingPathComponent(filename, isDirectory: false)
            if fileManager.fileExists(atPath: original.path) { return original.path }
        }
        return direct.isEmpty ? nil : direct
    }

    private func readableCacheFile(_ url: URL) -> Bool {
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
