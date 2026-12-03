import Foundation

extension AppState: FlaggedShotFieldMetadataStoring {
    func scheduleFlaggedShotFieldWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: "priority_trade_update"
        )
    }
}
