import Foundation

/// Property-entry results shared by Session View, the camera, and AppState.
struct FastRuntimeEntryTimings: Equatable {
    let targetSessionID: UUID
    let rpcMilliseconds: Double
    let contextMilliseconds: Double
    let tempStorageMilliseconds: Double?
    let releaseMilliseconds: Double?
    let totalMilliseconds: Double
}

struct FastRuntimeEntryResult: Equatable {
    let propertyID: UUID
    let propertyName: String
    let sessionType: SessionType
    let entryState: PropertyEntryState?
    let lockSessionID: UUID?
    let entryBlock: CaptureSessionEntryBlock?
    let isCurrentDeviceOccupiedClaim: Bool
    let requiresFallback: Bool
    let reason: String?
    let contextSource: String
    let context: ActiveCaptureContext?
    let tempStorageRoot: URL?
    let didReleasePrototypeClaim: Bool
    let releaseErrorMessage: String?
    let timings: FastRuntimeEntryTimings
}

struct FastRuntimeEntryReleaseResult: Equatable {
    let propertyID: UUID
    let propertyName: String
    let probeSessionID: UUID
    let lockSessionID: UUID?
    let entryState: PropertyEntryState?
    let reason: String?
    let didRelease: Bool
    let message: String
    let rpcMilliseconds: Double
    let releaseMilliseconds: Double?
    let totalMilliseconds: Double
}

