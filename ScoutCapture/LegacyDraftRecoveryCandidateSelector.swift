import Foundation

/// Selects only local draft photos that can be considered for fast-camera recovery.
protocol LegacyDraftRecoveryCandidateSelecting {
    func capturedShots(
        session: Session,
        metadata: SessionMetadata,
        propertyID: UUID,
        currentUserID: UUID?,
        wasFinalized: Bool,
        indexedSessionID: UUID?,
        indexedNewestCapture: Date
    ) -> [ShotMetadata]?
}

struct LegacyDraftRecoveryCandidateSelector: LegacyDraftRecoveryCandidateSelecting {
    func capturedShots(
        session: Session,
        metadata: SessionMetadata,
        propertyID: UUID,
        currentUserID: UUID?,
        wasFinalized: Bool,
        indexedSessionID: UUID?,
        indexedNewestCapture: Date
    ) -> [ShotMetadata]? {
        // The property's current organization can differ from its captured
        // organization. Local session identity and actor ownership are decisive.
        guard metadata.status == .draft,
              !metadata.isSealed,
              metadata.propertyID == propertyID,
              metadata.sessionID == session.id,
              !wasFinalized,
              metadata.capturedByUserID == nil || metadata.capturedByUserID == currentUserID else {
            return nil
        }
        let captured = metadata.shots.filter { $0.isActiveForDefaultWorkflows }
        let newestCapture = captured.map(\.createdAt).max() ?? .distantPast
        guard !captured.isEmpty,
              indexedSessionID != session.id,
              indexedSessionID == nil || newestCapture > indexedNewestCapture else {
            return nil
        }
        return captured
    }
}
