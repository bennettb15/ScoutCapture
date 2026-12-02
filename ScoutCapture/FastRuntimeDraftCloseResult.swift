import Foundation

/// Draft-exit outcome shared by the camera and Session View.
struct FastRuntimeDraftCloseTimings: Equatable {
    let persistMilliseconds: Double?
    let releaseMilliseconds: Double?
    let cleanupMilliseconds: Double?
    let totalMilliseconds: Double
}

struct FastRuntimeDraftCloseResult: Equatable {
    let propertyID: UUID
    let propertyName: String
    let sessionID: UUID
    let draftPersisted: Bool
    let photoCount: Int
    let lockAction: String
    let tempDiscarded: Bool
    let draftRootPath: String?
    let errorMessage: String?
    let timings: FastRuntimeDraftCloseTimings
}
