import Foundation

/// Deletes only owned draft folders and prunes old incomplete temp captures.
protocol FastRuntimeDraftStorageCleaning {
    func exists(at root: URL) -> Bool
    @discardableResult func removeRootIfPresent(at root: URL) throws -> Bool
    func removeCompletionRoots(storageRoot: URL?, summary: FastRuntimeSavedDraftSummary?,
                               context: ActiveCaptureContext, draftsRoot: URL?, tempRoot: URL) -> Int
    func pruneStaleTempRoots(at root: URL, now: Date, excludingSessionID: UUID?,
                             olderThan: TimeInterval) -> Int
}

struct FileFastRuntimeDraftStorageCleaner: FastRuntimeDraftStorageCleaning {
    var fileManager: FileManager = .default

    func exists(at root: URL) -> Bool {
        fileManager.fileExists(atPath: root.path)
    }

    @discardableResult
    func removeRootIfPresent(at root: URL) throws -> Bool {
        guard exists(at: root) else { return false }
        try fileManager.removeItem(at: root)
        return true
    }

    func removeCompletionRoots(storageRoot: URL?, summary: FastRuntimeSavedDraftSummary?,
                               context: ActiveCaptureContext, draftsRoot: URL?, tempRoot: URL) -> Int {
        let stableRoot = draftsRoot?
            .appendingPathComponent("Drafts", isDirectory: true)
            .appendingPathComponent(context.propertyID.uuidString, isDirectory: true)
            .appendingPathComponent(context.sessionID.uuidString, isDirectory: true)
        let candidates = [
            storageRoot,
            summary.map { URL(fileURLWithPath: $0.draftRootPath, isDirectory: true) },
            stableRoot
        ]
        var removed = 0
        var seenPaths: Set<String> = []
        for candidate in candidates.compactMap({ $0 }) {
            let standardized = candidate.standardizedFileURL
            guard seenPaths.insert(standardized.path).inserted,
                  isOwnedRoot(standardized, context: context,
                              draftsRoot: draftsRoot, tempRoot: tempRoot),
                  fileManager.fileExists(atPath: standardized.path) else { continue }
            if (try? fileManager.removeItem(at: standardized)) != nil { removed += 1 }
        }
        return removed
    }

    private func isOwnedRoot(_ url: URL, context: ActiveCaptureContext,
                             draftsRoot: URL?, tempRoot: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let property = context.propertyID.uuidString
        let session = context.sessionID.uuidString
        if let draftsRoot {
            let expectedDraft = "\(draftsRoot.standardizedFileURL.path)/Drafts/\(property)/\(session)"
            if path == expectedDraft { return true }
        }
        return path == "\(tempRoot.standardizedFileURL.path)/\(property)/\(session)"
    }

    func pruneStaleTempRoots(at root: URL, now: Date, excludingSessionID: UUID?,
                             olderThan: TimeInterval) -> Int {
        guard let propertyFolders = try? fileManager.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return 0 }
        var removed = 0
        for propertyFolder in propertyFolders {
            guard (try? propertyFolder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let sessionFolders = try? fileManager.contentsOfDirectory(
                    at: propertyFolder,
                    includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey, .creationDateKey],
                    options: [.skipsHiddenFiles]
                  ) else { continue }
            for sessionFolder in sessionFolders {
                guard (try? sessionFolder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                    continue
                }
                if sessionFolder.lastPathComponent.caseInsensitiveCompare(
                    excludingSessionID?.uuidString ?? ""
                ) == .orderedSame { continue }
                let completionMarker = sessionFolder
                    .appendingPathComponent("Metadata", isDirectory: true)
                    .appendingPathComponent("complete-requested-at.json", isDirectory: false)
                if fileManager.fileExists(atPath: completionMarker.path) { continue }
                let values = try? sessionFolder.resourceValues(
                    forKeys: [.contentModificationDateKey, .creationDateKey]
                )
                let ageDate = values?.contentModificationDate ?? values?.creationDate ?? .distantPast
                guard now.timeIntervalSince(ageDate) >= olderThan else { continue }
                if (try? fileManager.removeItem(at: sessionFolder)) != nil { removed += 1 }
            }
            if let remaining = try? fileManager.contentsOfDirectory(
                at: propertyFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ), remaining.isEmpty {
                try? fileManager.removeItem(at: propertyFolder)
            }
        }
        return removed
    }
}
