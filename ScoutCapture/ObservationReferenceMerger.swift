import Foundation

/// A server shot reference projected into an existing local issue.
struct FlaggedShotReference {
    let issueID: UUID?
    let shot: Shot
    let guidedShot: GuidedShot?
}

/// Reconciles remote issue/photo references into the local observation list.
protocol ObservationReferenceMerging {
    func mergeRemoteFlaggedReferenceObservations(
        propertyID: UUID,
        sessionID: UUID,
        metadata: SessionMetadata
    ) throws

    @discardableResult
    func mergeRemoteFlaggedShotReferences(
        propertyID: UUID,
        references: [FlaggedShotReference]
    ) throws -> Int
}

struct LocalObservationReferenceMerger: ObservationReferenceMerging {
    let store: LocalStore

    func mergeRemoteFlaggedReferenceObservations(
        propertyID: UUID,
        sessionID: UUID,
        metadata: SessionMetadata
    ) throws {
        try store.mergeRemoteFlaggedReferenceObservations(
            propertyID: propertyID, sessionID: sessionID, metadata: metadata
        )
    }

    @discardableResult
    func mergeRemoteFlaggedShotReferences(
        propertyID: UUID,
        references: [FlaggedShotReference]
    ) throws -> Int {
        try store.mergeRemoteFlaggedShotReferences(propertyID: propertyID, references: references)
    }
}
