import Foundation

enum CaptureProfileLockPolicy {
    static func hasLockingActivity(
        in session: Session,
        metadata: SessionMetadata?,
        observations: [Observation]
    ) -> Bool {
        if metadata?.shots.isEmpty == false { return true }
        if metadata?.flaggedIssues.isEmpty == false { return true }
        return observations.contains { belongsToLockSession($0, session: session) }
    }

    static func belongsToLockSession(_ observation: Observation, session: Session) -> Bool {
        if observation.sessionID == session.id { return true }
        if observation.updatedInSessionID == session.id { return true }
        if observation.resolvedInSessionID == session.id { return true }
        if observation.historyEvents.contains(where: { $0.sessionID == session.id }) { return true }
        guard observation.sessionID == nil else { return false }
        let sessionEnd = session.endedAt ?? Date.distantFuture
        return observation.createdAt >= session.startedAt && observation.createdAt <= sessionEnd
    }
}
