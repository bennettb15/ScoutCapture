import Foundation

struct FastLaneImagePathSources {
    let sessions: any SessionCatalogReading
    let files: any SessionFileLocating
}

/// Resolves saved camera/reference paths without exposing the lookup strategy
/// to Guided, Active Issues, or the gallery UI.
protocol FastLaneLocalImagePathResolving {
    func resolve(
        _ candidate: String?,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneImagePathSources,
        indexedPathForFilename: (String) -> String?
    ) -> String?
}

struct LocalFastLaneImagePathResolver: FastLaneLocalImagePathResolving {
    var fileManager: FileManager = .default

    func resolve(
        _ candidate: String?,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneImagePathSources,
        indexedPathForFilename: (String) -> String?
    ) -> String? {
        guard let storedPath = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
              !storedPath.isEmpty else { return nil }
        if isReadable(URL(fileURLWithPath: storedPath)) { return storedPath }
        if !storedPath.hasPrefix("/"),
           let resolved = sources.files.resolveSessionRelativeFileURL(
            propertyID: propertyID,
            sessionID: currentSessionID,
            relativePath: storedPath
           ), isReadable(resolved) {
            return resolved.path
        }
        return repair(
            storedPath,
            propertyID: propertyID,
            currentSessionID: currentSessionID,
            sources: sources,
            indexedPathForFilename: indexedPathForFilename
        )
    }

    private func repair(
        _ storedPath: String,
        propertyID: UUID,
        currentSessionID: UUID,
        sources: FastLaneImagePathSources,
        indexedPathForFilename: (String) -> String?
    ) -> String? {
        let filename = URL(fileURLWithPath: storedPath).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !filename.isEmpty else { return nil }

        let storedSessionID: UUID? = {
            let components = URL(fileURLWithPath: storedPath).pathComponents
            for (index, component) in components.enumerated() where component == "Sessions" {
                let nextIndex = components.index(after: index)
                guard components.indices.contains(nextIndex),
                      let sessionID = UUID(uuidString: components[nextIndex]) else { continue }
                return sessionID
            }
            return nil
        }()
        let sessionIDs = storedSessionID.map { [$0] } ??
            (((try? sources.sessions.fetchSessions(propertyID: propertyID)) ?? [])
                .sorted { $0.startedAt > $1.startedAt }
                .map(\.id))

        for sessionID in sessionIDs {
            let original = sources.files.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
                .appendingPathComponent(filename, isDirectory: false)
            if isReadable(original) { return original.path }

            let fastRuntime = fileManager.temporaryDirectory
                .appendingPathComponent("ScoutCaptureFastRuntimePrototype", isDirectory: true)
                .appendingPathComponent(propertyID.uuidString, isDirectory: true)
                .appendingPathComponent(sessionID.uuidString, isDirectory: true)
                .appendingPathComponent("Originals", isDirectory: true)
                .appendingPathComponent(filename, isDirectory: false)
            if isReadable(fastRuntime) { return fastRuntime.path }

            if let shotID = shotID(from: filename) {
                let cache = StorageRoot.galleryMediaCacheURL(
                    propertyID: propertyID,
                    sessionID: sessionID,
                    shotID: shotID,
                    filename: filename
                )
                if isReadable(cache) { return cache.path }
            }
        }

        // Old paths without a session component can still refer to a cached
        // image or one found by the property-wide filename index.
        if storedSessionID == nil, let shotID = shotID(from: filename) {
            for sessionID in Set([currentSessionID] + sessionIDs) {
                let cache = StorageRoot.galleryMediaCacheURL(
                    propertyID: propertyID,
                    sessionID: sessionID,
                    shotID: shotID,
                    filename: filename
                )
                if isReadable(cache) { return cache.path }
            }
        }
        if let indexed = indexedPathForFilename(filename),
           isReadable(URL(fileURLWithPath: indexed)) {
            return indexed
        }
        return nil
    }

    private func shotID(from filename: String) -> UUID? {
        UUID(uuidString: URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent)
    }

    private func isReadable(_ url: URL) -> Bool {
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
