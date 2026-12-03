import Foundation

protocol CaptureProfileSessionStateReading: CaptureProfileHistoryReading, CaptureProfileActivityReading {}

struct CaptureProfileSessionState {
    let selectedProfile: CaptureProfile?
    let propertyProfile: CaptureProfile?
    let sessionProfile: CaptureProfile?
    let isLocked: Bool
}

struct CaptureProfileSessionStateUseCase {
    let reader: any CaptureProfileSessionStateReading

    func load(propertyID: UUID, sessionID: UUID) -> CaptureProfileSessionState? {
        guard let metadata = try? reader.cameraSessionMetadata(
            propertyID: propertyID, sessionID: sessionID
        ) else { return nil }

        let inheritance = CaptureProfileInheritanceUseCase(reader: reader)
        let sessionProfile = CaptureProfile(storedValue: metadata.captureProfile)
        let propertyProfile = inheritance.storedProfile(propertyID: propertyID)
        let selectedProfile = sessionProfile ?? inheritance.inheritedProfile(
            propertyID: propertyID, currentSessionID: sessionID
        )
        let isLocked = !CaptureProfileLockUseCase(reader: reader).isUnlockAllowed(
            propertyID: propertyID,
            currentSessionID: sessionID,
            currentMetadata: metadata
        )
        return CaptureProfileSessionState(
            selectedProfile: selectedProfile,
            propertyProfile: propertyProfile,
            sessionProfile: sessionProfile,
            isLocked: isLocked
        )
    }
}
