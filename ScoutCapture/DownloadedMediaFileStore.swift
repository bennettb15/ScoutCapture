import Foundation

/// Owns local placement and presence checks for downloaded photo media.
protocol DownloadedMediaFileStoring {
    func galleryCacheURL(propertyID: UUID, sessionID: UUID, shotID: UUID, filename: String) -> URL
    func exists(at url: URL) -> Bool
    func hasBytes(at url: URL) -> Bool
    func byteSizeIfPresent(at url: URL) -> Int?
    func loadMapped(at url: URL) throws -> Data
    func save(_ data: Data, to url: URL) throws
}

struct LocalDownloadedMediaFileStore: DownloadedMediaFileStoring {
    var fileManager: FileManager = .default

    func galleryCacheURL(propertyID: UUID, sessionID: UUID, shotID: UUID, filename: String) -> URL {
        StorageRoot.galleryMediaCacheURL(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            filename: filename
        )
    }

    func exists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func hasBytes(at url: URL) -> Bool {
        ((try? fileManager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0) > 0
    }

    func byteSizeIfPresent(at url: URL) -> Int? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.intValue
    }

    func loadMapped(at url: URL) throws -> Data {
        try Data(contentsOf: url, options: [.mappedIfSafe])
    }

    func save(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }
}
