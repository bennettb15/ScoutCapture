import Foundation

struct GuidedReferenceSessionOrder {
    func priorSessions(
        currentSession: Session?,
        baselineSessionID: UUID?,
        orderedSessions: [Session]
    ) -> [Session] {
        guard let currentSession else { return [] }
        return orderedSessions
            .filter { session in
                session.id != currentSession.id &&
                session.id != baselineSessionID &&
                session.deletedAt == nil &&
                session.startedAt < currentSession.startedAt
            }
            .sorted { lhs, rhs in
                let lhsFinalized = isFinalized(lhs)
                let rhsFinalized = isFinalized(rhs)
                if lhsFinalized != rhsFinalized {
                    return lhsFinalized && !rhsFinalized
                }
                let lhsDate = sortDate(lhs)
                let rhsDate = sortDate(rhs)
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
                return lhs.startedAt > rhs.startedAt
            }
    }

    func isFinalized(_ session: Session) -> Bool {
        session.status == .completed ||
        session.isSealed ||
        session.exportedAt != nil ||
        session.firstDeliveredAt != nil
    }

    func sortDate(_ session: Session) -> Date {
        session.firstDeliveredAt ?? session.exportedAt ?? session.endedAt ?? session.startedAt
    }
}
