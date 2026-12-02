import Foundation

/// Keeps the camera's original-file lookup and durable copy independent of AppState.
protocol FastRuntimeOriginalFileHandling {
    func resolve(_ shot: FastRuntimeShotRecord) -> String?
    func ensureDurableProjection(_ shot: FastRuntimeShotRecord) -> String?
}

struct LocalFastRuntimeOriginalFileHandler: FastRuntimeOriginalFileHandling {
    let store: LocalStore
    var fileManager: FileManager = .default

    func resolve(_ shot: FastRuntimeShotRecord) -> String? {
        let direct = shot.localFilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !direct.isEmpty, fileManager.fileExists(atPath: direct) {
            return direct
        }
        let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if let resolved = store.resolveSessionRelativeFileURL(
            propertyID: shot.propertyID,
            sessionID: shot.sessionID,
            relativePath: relativePath
        ) {
            return resolved.path
        }
        let filename = URL(fileURLWithPath: relativePath.isEmpty ? direct : relativePath).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !filename.isEmpty {
            let originalsFallback = store
                .originalsFolderURL(propertyID: shot.propertyID, sessionID: shot.sessionID)
                .appendingPathComponent(filename, isDirectory: false)
            if fileManager.fileExists(atPath: originalsFallback.path) {
                return originalsFallback.path
            }
        }
        return direct.isEmpty ? nil : direct
    }

    func ensureDurableProjection(_ shot: FastRuntimeShotRecord) -> String? {
        let sourcePath = resolve(shot)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !sourcePath.isEmpty,
              fileManager.fileExists(atPath: sourcePath) else {
            return nil
        }

        let sourceURL = URL(fileURLWithPath: sourcePath, isDirectory: false)
        let filename: String = {
            let relativeLeaf = URL(fileURLWithPath: shot.originalRelativePath).lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !relativeLeaf.isEmpty {
                return relativeLeaf
            }
            let sourceLeaf = sourceURL.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
            if !sourceLeaf.isEmpty {
                return sourceLeaf
            }
            return "\(shot.id.uuidString).jpg"
        }()

        do {
            try store.ensureSessionFileStorage(propertyID: shot.propertyID, sessionID: shot.sessionID)
            let originalsRoot = store.originalsFolderURL(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID
            )
            let destinationURL = originalsRoot.appendingPathComponent(filename, isDirectory: false)
            if destinationURL.standardizedFileURL.path == sourceURL.standardizedFileURL.path {
                return destinationURL.path
            }
            if !fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
            }
            return destinationURL.path
        } catch {
            print("[FastLaneProjection] durable_projection_copy_failed propertyID=\(shot.propertyID.uuidString) sessionID=\(shot.sessionID.uuidString) shotID=\(shot.id.uuidString) error=\(error.localizedDescription)")
            return sourcePath
        }
    }
}
