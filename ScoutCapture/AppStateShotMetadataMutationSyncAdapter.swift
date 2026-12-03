import Foundation

extension AppState: ShotMetadataMutationSyncing {
    func scheduleShotMetadataMutationSync(
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        reason: String
    ) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: reason
        )
    }
}
