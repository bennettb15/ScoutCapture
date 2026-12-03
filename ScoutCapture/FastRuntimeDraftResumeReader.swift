import Foundation

struct FastRuntimeResolvedDraft {
    let summary: FastRuntimeSavedDraftSummary
    let storageRoot: URL
    let metadataURL: URL
    let didRelocate: Bool
}

/// Resolves saved draft paths and reads its capture metadata after a restart.
protocol FastRuntimeDraftResumeReading: Sendable {
    func resolve(summary: FastRuntimeSavedDraftSummary, stableRoot: URL?) -> FastRuntimeResolvedDraft
    func exists(at url: URL) -> Bool
    func loadShots(at metadataURL: URL) -> [FastRuntimeShotRecord]
}

struct FileFastRuntimeDraftResumeReader: FastRuntimeDraftResumeReading {
    var fileManager: FileManager = .default

    func resolve(summary: FastRuntimeSavedDraftSummary, stableRoot: URL?) -> FastRuntimeResolvedDraft {
        let indexedRoot = URL(fileURLWithPath: summary.draftRootPath, isDirectory: true)
        let indexedMetadataURL = URL(fileURLWithPath: summary.metadataPath, isDirectory: false)
        if exists(at: indexedRoot) {
            return FastRuntimeResolvedDraft(summary: summary, storageRoot: indexedRoot,
                                            metadataURL: indexedMetadataURL, didRelocate: false)
        }
        guard let stableRoot, exists(at: stableRoot) else {
            return FastRuntimeResolvedDraft(summary: summary, storageRoot: indexedRoot,
                                            metadataURL: indexedMetadataURL, didRelocate: false)
        }
        let stableMetadataURL = stableRoot.appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("fast-lane-shots.json", isDirectory: false)
        let relocated = FastRuntimeSavedDraftSummary(
            propertyID: summary.propertyID, sessionID: summary.sessionID, orgID: summary.orgID,
            sessionType: summary.sessionType, fullDocumentationMode: summary.fullDocumentationMode,
            ownerUserID: summary.ownerUserID, ownerEmail: summary.ownerEmail,
            ownerDeviceID: summary.ownerDeviceID, createdAt: summary.createdAt,
            updatedAt: summary.updatedAt, photoCount: summary.photoCount,
            lastLocationMode: summary.lastLocationMode, lastMetadataContext: summary.lastMetadataContext,
            draftRootPath: stableRoot.path, metadataPath: stableMetadataURL.path
        )
        return FastRuntimeResolvedDraft(summary: relocated, storageRoot: stableRoot,
                                        metadataURL: stableMetadataURL, didRelocate: true)
    }

    func exists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func loadShots(at metadataURL: URL) -> [FastRuntimeShotRecord] {
        guard let data = try? Data(contentsOf: metadataURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([FastRuntimeShotRecord].self, from: data)) ?? []
    }
}
