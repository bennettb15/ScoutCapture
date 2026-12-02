import Foundation

/// Persists versioned session checkpoints. The same snapshot stream carries
/// unfinished drafts and sealed sessions; media bytes use MediaTransferRepository.
protocol DraftCheckpointRepository {
    func insert(_ row: DraftCheckpointRow) async throws
    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [DraftCheckpointRow]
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
