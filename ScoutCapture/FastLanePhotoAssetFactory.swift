import Foundation

/// Makes a viewer asset only when its local original is available.
protocol FastLanePhotoAssetCreating {
    func asset(localPath: String, creationDate: Date?) -> ReportAsset?
}

struct FastLanePhotoAssetFactory: FastLanePhotoAssetCreating {
    let fileExists: (String) -> Bool

    init(fileExists: @escaping (String) -> Bool = ReportAssetPathResolver.fileExists(atPath:)) {
        self.fileExists = fileExists
    }

    func asset(localPath: String, creationDate: Date?) -> ReportAsset? {
        guard fileExists(localPath) else { return nil }
        let url = URL(fileURLWithPath: localPath, isDirectory: false)
        return ReportAsset(
            localIdentifier: localPath,
            fileURL: url,
            creationDate: creationDate,
            pixelWidth: 0,
            pixelHeight: 0,
            originalFilename: url.lastPathComponent
        )
    }
}
