import Foundation

struct ReportLibraryMediaFile {
    let url: URL
    let creationDate: Date?
}

/// Answers the gallery's local file-presence and legacy-folder queries.
protocol ReportLibraryMediaFileReading {
    func firstExistingURL(in candidates: [URL]) -> URL?
    func originalFiles(in folder: URL) -> [ReportLibraryMediaFile]
}

struct LocalReportLibraryMediaFileReader: ReportLibraryMediaFileReading {
    private let fileManager = FileManager.default

    func firstExistingURL(in candidates: [URL]) -> URL? {
        candidates.first { fileManager.fileExists(atPath: $0.path) }
    }

    func originalFiles(in folder: URL) -> [ReportLibraryMediaFile] {
        guard fileManager.fileExists(atPath: folder.path) else { return [] }
        let urls = (try? fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.compactMap { url in
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else { return nil }
            let created = (attributes[.creationDate] as? Date) ?? (attributes[.modificationDate] as? Date)
            return ReportLibraryMediaFile(url: url, creationDate: created)
        }
    }
}
