import Foundation

/// Finds locally readable property photos for Guided and issue reference lookup.
protocol FastLanePropertyImageIndexing: Sendable {
    func index(propertyID: UUID, sessionsURL: URL) -> [String: String]
}

struct LocalFastLanePropertyImageIndexer: FastLanePropertyImageIndexing {
    let cacheRootURL: URL?

    nonisolated init(cacheRootURL: URL? = nil) {
        self.cacheRootURL = cacheRootURL
    }

    nonisolated func index(propertyID: UUID, sessionsURL: URL) -> [String: String] {
        let cacheRoot = cacheRootURL ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ScoutCaptureGallery", isDirectory: true)
        let cacheURL = cacheRoot.appendingPathComponent(propertyID.uuidString, isDirectory: true)
        let fileManager = FileManager.default
        var pathsByFilename: [String: String] = [:]

        for root in [sessionsURL, cacheURL] {
            let sessionURLs = (try? fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            for sessionURL in sessionURLs {
                let imageFolder = root == sessionsURL
                    ? sessionURL.appendingPathComponent("Originals", isDirectory: true)
                    : sessionURL
                let imageURLs = (try? fileManager.contentsOfDirectory(
                    at: imageFolder,
                    includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                )) ?? []
                for imageURL in imageURLs where Self.isLocallyReadable(imageURL) {
                    let filename = imageURL.lastPathComponent.lowercased()
                    if pathsByFilename[filename] == nil {
                        pathsByFilename[filename] = imageURL.path
                    }
                }
            }
        }
        return pathsByFilename
    }

    private nonisolated static func isLocallyReadable(_ url: URL) -> Bool {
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
