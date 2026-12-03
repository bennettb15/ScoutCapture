import Foundation

/// Values shown when a saved session differs from its current cloud record.
struct CaptureSessionCoordinationDiff: Equatable, Identifiable {
    let id: String
    let label: String
    let remoteValue: String
    let localValue: String
}

struct CaptureSessionCoordinationConflictReview: Equatable {
    let sessionID: UUID
    let diffs: [CaptureSessionCoordinationDiff]
}
