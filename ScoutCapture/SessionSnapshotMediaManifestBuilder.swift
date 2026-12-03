import Foundation

/// Maps local and archived photo files to the same backend-neutral snapshot manifest.
struct SessionSnapshotMediaManifestBuilder {
    static func liveItem(
        for shot: ShotMetadata,
        propertyID: UUID,
        sessionID: UUID,
        sessionFileLocator: any SessionFileLocating,
        mediaFileStore: any DownloadedMediaFileStoring,
        previewFilename: (String?) -> String?
    ) -> DraftCheckpointMediaManifestItem {
        let relativePath = trimmedNonEmpty(shot.originalRelativePath)
        let localOriginalExists: Bool
        if let relativePath,
           let fileURL = sessionFileLocator.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: relativePath
           ) {
            localOriginalExists = mediaFileStore.exists(at: fileURL)
        } else {
            localOriginalExists = false
        }
        return item(for: shot, relativePath: relativePath,
                    localOriginalExists: localOriginalExists, previewFilename: previewFilename)
    }

    static func archivedItem(
        for shot: ShotMetadata,
        payloadRoot: URL,
        mediaFileStore: any DownloadedMediaFileStoring,
        previewFilename: (String?) -> String?
    ) -> DraftCheckpointMediaManifestItem {
        let relativePath = trimmedNonEmpty(shot.originalRelativePath)
        let localOriginalExists: Bool
        if let relativePath {
            localOriginalExists = mediaFileStore.exists(
                at: payloadRoot.appendingPathComponent(relativePath, isDirectory: false)
            )
        } else {
            localOriginalExists = false
        }
        return item(for: shot, relativePath: relativePath,
                    localOriginalExists: localOriginalExists, previewFilename: previewFilename)
    }

    private static func item(
        for shot: ShotMetadata,
        relativePath: String?,
        localOriginalExists: Bool,
        previewFilename: (String?) -> String?
    ) -> DraftCheckpointMediaManifestItem {
        DraftCheckpointMediaManifestItem(
            id: shot.shotID,
            originalFilenamePreview: previewFilename(shot.originalFilename),
            originalRelativePathPresent: relativePath != nil,
            originalByteSize: shot.originalByteSize,
            localOriginalExists: localOriginalExists,
            storageBucketPresent: trimmedNonEmpty(shot.storageBucket) != nil,
            storagePathPresent: trimmedNonEmpty(shot.storagePath) != nil,
            checksumPresent: trimmedNonEmpty(shot.checksumSHA256) != nil,
            storageByteSize: shot.byteSize,
            capturedByUserID: shot.capturedByUserID,
            capturedByEmail: trimmedNonEmpty(shot.capturedByEmail),
            uploadedByUserID: shot.uploadedByUserID,
            uploadedByEmail: trimmedNonEmpty(shot.uploadedByEmail)
        )
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
