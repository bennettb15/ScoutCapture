import Foundation

/// Locates a saved original for recovery without exposing storage layout to AppState.
protocol MediaRecoveryLocalFileResolving {
    func resolve(propertyID: UUID, sessionID: UUID, shot: ShotMetadata) -> URL?
    func exists(propertyID: UUID, sessionID: UUID, shot: ShotMetadata) -> Bool
}

struct LocalMediaRecoveryFileResolver: MediaRecoveryLocalFileResolving {
    let store: LocalStore
    var fileManager: FileManager = .default

    func resolve(propertyID: UUID, sessionID: UUID, shot: ShotMetadata) -> URL? {
        let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if let resolved = store.resolveSessionRelativeFileURL(
            propertyID: propertyID,
            sessionID: sessionID,
            relativePath: relativePath
        ), fileManager.fileExists(atPath: resolved.path) {
            return resolved
        }
        if !relativePath.isEmpty {
            let fallback = store
                .sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
                .appendingPathComponent(relativePath, isDirectory: false)
            if fileManager.fileExists(atPath: fallback.path) {
                return fallback
            }
        }
        guard let filename = Self.safeFilename(
            originalFilename: shot.originalFilename,
            originalRelativePath: shot.originalRelativePath
        ) else {
            return nil
        }
        let originalsFallback = store
            .originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
            .appendingPathComponent(filename, isDirectory: false)
        return fileManager.fileExists(atPath: originalsFallback.path) ? originalsFallback : nil
    }

    func exists(propertyID: UUID, sessionID: UUID, shot: ShotMetadata) -> Bool {
        let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if let resolved = store.resolveSessionRelativeFileURL(
            propertyID: propertyID,
            sessionID: sessionID,
            relativePath: relativePath
        ) {
            return fileManager.fileExists(atPath: resolved.path)
        }
        if !relativePath.isEmpty {
            let fallback = store
                .sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
                .appendingPathComponent(relativePath, isDirectory: false)
            if fileManager.fileExists(atPath: fallback.path) {
                return true
            }
        }
        guard let filename = Self.safeFilename(
            originalFilename: shot.originalFilename,
            originalRelativePath: shot.originalRelativePath
        ) else { return false }
        let originalsFallback = store
            .originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
            .appendingPathComponent(filename, isDirectory: false)
        return fileManager.fileExists(atPath: originalsFallback.path)
    }

    private static func safeFilename(originalFilename: String, originalRelativePath: String) -> String? {
        let filename = URL(fileURLWithPath: originalFilename).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty { return filename }
        let relativeFilename = URL(fileURLWithPath: originalRelativePath).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return relativeFilename.isEmpty ? nil : relativeFilename
    }
}
