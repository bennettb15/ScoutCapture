import Foundation

/// Persists versioned session checkpoints. The same snapshot stream carries
/// unfinished drafts and sealed sessions; media bytes use MediaTransferRepository.
/// Row records retain the existing snapshot field shape until feature models
/// move out of AppState.
protocol DraftCheckpointRepository {
    func insert(_ row: AppState.SessionSnapshotUploadRow) async throws
    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [AppState.SessionSnapshotUploadRow]
    func count(sessionID: UUID) async throws -> Int
    func claimRecoveredDraft(
        propertyID: UUID, sessionID: UUID, snapshotID: UUID, deviceID: String,
        missingOriginalShotCount: Int
    ) async throws -> String
    func claimOpenSavedDraftCapture(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String
    func releaseSavedDraftCaptureOccupancy(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String
}
