import Foundation

struct FastRuntimeSideControlCounts: Equatable {
    let activeIssueCount: Int
    let guidedRemainingCount: Int
    let checklistCount: Int

    static let empty = FastRuntimeSideControlCounts(
        activeIssueCount: 0,
        guidedRemainingCount: 0,
        checklistCount: 0
    )
}

struct FastRuntimeSideControlPayload: Equatable {
    let activeObservations: [Observation]
    let guidedShots: [GuidedShot]
    let retiredGuidedShots: [GuidedShot]

    static let empty = FastRuntimeSideControlPayload(
        activeObservations: [],
        guidedShots: [],
        retiredGuidedShots: []
    )
}

struct FastRuntimeOpeningSnapshot {
    let sessionShots: [ShotMetadata]
    let capturedGuidedIDsBySession: [UUID: Set<UUID>]
    let guidedShots: [GuidedShot]?
    let observations: [Observation]

    static let empty = FastRuntimeOpeningSnapshot(
        sessionShots: [],
        capturedGuidedIDsBySession: [:],
        guidedShots: nil,
        observations: []
    )
}
