import Foundation

protocol CaptureProfileHistoryReading {
    func storedPropertyCaptureProfile(propertyID: UUID) -> CaptureProfile?
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
}

struct CaptureProfileInheritanceUseCase {
    let reader: any CaptureProfileHistoryReading

    func storedProfile(propertyID: UUID) -> CaptureProfile? {
        reader.storedPropertyCaptureProfile(propertyID: propertyID)
    }

    func inheritedProfile(propertyID: UUID, currentSessionID: UUID) -> CaptureProfile? {
        if let stored = storedProfile(propertyID: propertyID) { return stored }

        let priorSessions = reader.cameraLocalSessions(propertyID: propertyID)
            .filter { $0.id != currentSessionID }
            .sorted { $0.startedAt > $1.startedAt }
        for session in priorSessions {
            guard let metadata = try? reader.cameraSessionMetadata(
                propertyID: propertyID, sessionID: session.id
            ), let profile = CaptureProfile(storedValue: metadata.captureProfile) else {
                continue
            }
            return profile
        }
        return nil
    }
}
