import Foundation

struct SessionMediaPruneResult {
    let removedFiles: Int
    let removedBytes: Int64
}

/// Reclaims local files only after AppState has checked completed-session eligibility.
protocol SessionMediaMaintaining {
    func offloadSessionMediaAssets(propertyID: UUID, sessionID: UUID) -> Int
    func pruneUploadedSessionMediaAssets(propertyID: UUID, sessionID: UUID) -> SessionMediaPruneResult
}

struct LocalSessionMediaMaintenance: SessionMediaMaintaining {
    let store: LocalStore

    func offloadSessionMediaAssets(propertyID: UUID, sessionID: UUID) -> Int {
        store.offloadSessionMediaAssets(propertyID: propertyID, sessionID: sessionID)
    }

    func pruneUploadedSessionMediaAssets(propertyID: UUID, sessionID: UUID) -> SessionMediaPruneResult {
        let result = store.pruneUploadedSessionMediaAssets(propertyID: propertyID, sessionID: sessionID)
        return SessionMediaPruneResult(removedFiles: result.removedFiles, removedBytes: result.removedBytes)
    }
}
