import Foundation

struct IssueViewerSessionPolicy {
    func sessionID(
        for observation: Observation,
        isCaptured: Bool,
        currentSessionID: UUID?
    ) -> UUID? {
        if isCaptured {
            return observation.updatedInSessionID
                ?? observation.resolvedInSessionID
                ?? currentSessionID
                ?? observation.sessionID
        }
        return observation.sessionID
            ?? observation.updatedInSessionID
            ?? currentSessionID
    }
}
