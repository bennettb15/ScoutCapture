import Foundation

protocol FlaggedShotFieldMetadataStoring {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws
    func scheduleFlaggedShotFieldWrite(propertyID: UUID, sessionID: UUID, shotID: UUID)
}

struct FlaggedShotFieldOverrideUseCase {
    let store: any FlaggedShotFieldMetadataStoring

    @discardableResult
    func apply(
        propertyID: UUID,
        sessionID: UUID?,
        shotID: UUID,
        normalizedPriority: String,
        trade: String,
        now: Date = Date()
    ) -> Bool {
        let trimmedTrade = trade.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateSessionIDs: [UUID]
        if let sessionID {
            candidateSessionIDs = [sessionID]
        } else {
            candidateSessionIDs = store.cameraLocalSessions(propertyID: propertyID)
                .sorted { $0.startedAt > $1.startedAt }
                .map(\.id)
        }

        for candidateSessionID in candidateSessionIDs {
            guard var metadata = try? store.cameraSessionMetadata(
                propertyID: propertyID, sessionID: candidateSessionID
            ), let index = metadata.shots.firstIndex(where: { $0.shotID == shotID }) else {
                continue
            }
            metadata.shots[index].priority = normalizedPriority.isEmpty ? nil : normalizedPriority
            metadata.shots[index].trade = trimmedTrade.isEmpty ? nil : trimmedTrade
            metadata.shots[index].updatedAt = now
            do {
                try store.cameraSaveSessionMetadata(
                    propertyID: propertyID,
                    sessionID: candidateSessionID,
                    metadata: metadata
                )
                store.scheduleFlaggedShotFieldWrite(
                    propertyID: propertyID, sessionID: candidateSessionID, shotID: shotID
                )
                return true
            } catch {
                return false
            }
        }
        return false
    }
}
