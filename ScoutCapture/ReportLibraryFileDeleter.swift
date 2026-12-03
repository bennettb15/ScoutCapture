import Foundation

/// Deletes selected local gallery files while preserving serialized file access.
protocol ReportLibraryFileDeleting {
    func deleteFiles(localIdentifiers: [String]) -> Bool
}

struct LocalReportLibraryFileDeleter: ReportLibraryFileDeleting {
    let store: LocalStore
    var fileManager: FileManager = .default

    func deleteFiles(localIdentifiers: [String]) -> Bool {
        var success = true
        store.performFileIOSync {
            for identifier in Set(localIdentifiers) {
                let path = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !path.isEmpty, fileManager.fileExists(atPath: path) else { continue }
                do {
                    try fileManager.removeItem(atPath: path)
                } catch {
                    success = false
                }
            }
        }
        return success
    }
}
