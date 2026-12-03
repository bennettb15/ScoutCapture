import Foundation

// AppState supplies the existing local metadata store and sync scheduler to the
// reclassification use case. The use case itself depends only on its interface.
extension AppState: ShotLocationMetadataStoring {
    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: "location_classification_update"
        )
    }
}
