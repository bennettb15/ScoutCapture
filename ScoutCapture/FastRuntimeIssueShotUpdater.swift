import Foundation

struct FastRuntimeIssueShotUpdate {
    let metadataURL: URL
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID
    let issueID: UUID
    let captureKind: String
    let reason: String?
    let priority: String
    let trade: String?
    let issueStatus: String?
}

/// Updates the local capture record after an issue's details change.
protocol FastRuntimeIssueShotUpdating {
    @discardableResult func update(_ request: FastRuntimeIssueShotUpdate) -> Bool
}

struct LocalFastRuntimeIssueShotUpdater: FastRuntimeIssueShotUpdating {
    func update(_ request: FastRuntimeIssueShotUpdate) -> Bool {
        guard let data = try? Data(contentsOf: request.metadataURL) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var shots = try? decoder.decode([FastRuntimeShotRecord].self, from: data),
              let index = shots.firstIndex(where: {
                  $0.id == request.shotID &&
                      $0.propertyID == request.propertyID &&
                      $0.sessionID == request.sessionID
              }) else { return false }

        let existing = shots[index]
        let metadata = AppState.normalizedFastRuntimeMetadataContext(
            existing.metadataContext,
            fallbackLocationMode: existing.captureLocationMode
        )
        let updatedMetadata = AppState.FastRuntimeCaptureMetadataContext(
            captureProfile: metadata.captureProfile,
            locationMode: metadata.locationMode,
            building: metadata.building,
            elevation: metadata.elevation,
            detailType: metadata.detailType,
            trade: request.trade ?? metadata.trade,
            detailNote: request.reason ?? metadata.detailNote,
            priority: request.priority.isEmpty ? metadata.priority : request.priority,
            angleIndex: metadata.angleIndex,
            shotKey: metadata.shotKey,
            isGuided: metadata.isGuided,
            isFlagged: true,
            issueID: request.issueID,
            issueStatus: request.issueStatus ?? metadata.issueStatus,
            captureIntentSource: metadata.captureIntentSource
        )
        shots[index] = FastRuntimeShotRecord(
            id: existing.id,
            sessionID: existing.sessionID,
            propertyID: existing.propertyID,
            orgID: existing.orgID,
            sessionType: existing.sessionType,
            capturedAt: existing.capturedAt,
            localFilePath: existing.localFilePath,
            originalRelativePath: existing.originalRelativePath,
            captureKind: request.captureKind,
            firstCaptureKind: existing.firstCaptureKind,
            captureLocationMode: existing.captureLocationMode,
            metadataContext: updatedMetadata
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let updated = try? encoder.encode(shots) else { return false }
        do {
            try updated.write(to: request.metadataURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
