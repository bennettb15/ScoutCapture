import Foundation

struct SessionExportGalleryDirectories {
    let originals: URL
    let stamped: URL
}

/// Chooses the export staging location and prepares gallery-specific subfolders.
protocol SessionExportRootPreparing {
    func createRoot(propertyFolderName: String, sessionID: UUID) throws -> URL
    func prepareGalleryDirectories(in root: URL) throws -> SessionExportGalleryDirectories
}

struct LocalSessionExportRootPreparer: SessionExportRootPreparing {
    func createRoot(propertyFolderName: String, sessionID: UUID) throws -> URL {
        try StorageRoot.makeSessionExportRootFolder(
            propertyFolderName: propertyFolderName,
            sessionID: sessionID
        )
    }

    func prepareGalleryDirectories(in root: URL) throws -> SessionExportGalleryDirectories {
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        let stamped = root.appendingPathComponent("Stamped", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stamped, withIntermediateDirectories: true)
        return SessionExportGalleryDirectories(originals: originals, stamped: stamped)
    }
}
