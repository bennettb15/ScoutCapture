import Foundation

/// Storage failures shared by local adapters and AppState.
enum LocalStoreError: Error {
    case shuttingDown
    case propertyNotFound(UUID)
    case organizationNotFound(UUID)
    case observationNotFound(UUID)
    case sessionNotFound(UUID)
    case shotNotFound(UUID)
    case guidedShotNotFound(UUID)
    case guidedShotLifecycleInvalidState(UUID)
    case shotLifecycleBlockedForSealedSession(UUID)
    case shotLifecycleBlankReason
    case shotLifecycleInvalidState(UUID, expected: ShotLifecycleState, actual: ShotLifecycleState)
    case noAvailableFolderID
    case deleteVerificationFailed(URL)
}
