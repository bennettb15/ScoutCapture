import Foundation

/// Locates a saved fast-capture photo across its direct path, cache, and session storage.
protocol FastLaneSavedShotPathResolving {
    func resolve(
        shot: FastRuntimeShotRecord,
        storageRoot: URL?,
        files: any SessionFileLocating
    ) -> String?
}

struct LocalFastLaneSavedShotPathResolver: FastLaneSavedShotPathResolving {
    func resolve(
        shot: FastRuntimeShotRecord,
        storageRoot: URL?,
        files: any SessionFileLocating
    ) -> String? {
        let direct = shot.localFilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !direct.isEmpty, ReportAssetPathResolver.fileExists(atPath: direct) {
            return direct
        }
        let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let galleryCacheURL = StorageRoot.galleryMediaCacheURL(
            propertyID: shot.propertyID,
            sessionID: shot.sessionID,
            shotID: shot.id,
            filename: relativePath
        )
        if Self.isLocallyReadable(galleryCacheURL) {
            return galleryCacheURL.path
        }
        if let resolved = files.resolveSessionRelativeFileURL(
            propertyID: shot.propertyID,
            sessionID: shot.sessionID,
            relativePath: relativePath
        ) {
            return resolved.path
        }
        guard let storageRoot else {
            return direct.isEmpty ? nil : direct
        }
        let relativeURL = storageRoot.appendingPathComponent(relativePath, isDirectory: false)
        if ReportAssetPathResolver.fileExists(atPath: relativeURL.path) {
            return relativeURL.path
        }
        let filename = URL(fileURLWithPath: relativePath.isEmpty ? direct : relativePath).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty {
            let originalsFallback = files.originalsFolderURL(propertyID: shot.propertyID, sessionID: shot.sessionID)
                .appendingPathComponent(filename, isDirectory: false)
            if ReportAssetPathResolver.fileExists(atPath: originalsFallback.path) {
                return originalsFallback.path
            }
        }
        return direct.isEmpty ? nil : direct
    }

    private static func isLocallyReadable(_ url: URL) -> Bool {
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
