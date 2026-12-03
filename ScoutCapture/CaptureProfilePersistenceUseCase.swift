import Foundation

protocol CaptureProfilePersistenceStoring {
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws
    func setSessionCaptureProfileSnapshot(propertyID: UUID, sessionID: UUID, profile: CaptureProfile) -> Bool
    func cameraSavePropertyCaptureProfilePreference(_ profile: CaptureProfile, for propertyID: UUID)
    func setPropertyCaptureProfileDefault(propertyID: UUID, profile: CaptureProfile) -> Bool
}

struct CaptureProfilePersistenceUseCase {
    let store: any CaptureProfilePersistenceStoring

    /// Returns the updated metadata so the caller can recompute its capture lock.
    func persistSession(
        propertyID: UUID,
        sessionID: UUID,
        profile: CaptureProfile,
        previousPropertyProfile: CaptureProfile?
    ) -> SessionMetadata? {
        guard var metadata = try? store.cameraSessionMetadata(
            propertyID: propertyID, sessionID: sessionID
        ) else { return nil }

        print(
            "[CaptureProfileSync] event=toggle_persist_request " +
            "propertyID=\(propertyID.uuidString) " +
            "sessionID=\(sessionID.uuidString) " +
            "previousSessionProfile=\(metadata.captureProfile ?? "nil") " +
            "previousPropertyProfile=\(previousPropertyProfile?.rawValue ?? "nil") " +
            "targetProfile=\(profile.rawValue)"
        )

        metadata.captureProfile = profile.rawValue
        if !store.setSessionCaptureProfileSnapshot(
            propertyID: propertyID, sessionID: sessionID, profile: profile
        ) {
            try? store.cameraSaveSessionMetadata(
                propertyID: propertyID, sessionID: sessionID, metadata: metadata
            )
        }
        return metadata
    }

    func persistProperty(propertyID: UUID, profile: CaptureProfile) {
        store.cameraSavePropertyCaptureProfilePreference(profile, for: propertyID)
        _ = store.setPropertyCaptureProfileDefault(propertyID: propertyID, profile: profile)
    }
}
