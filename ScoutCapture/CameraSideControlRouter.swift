import Foundation

struct CameraSideControlState {
    let initialReferenceSyncPending: Bool
    let activeIssueCount: Int
    let cachedActiveIssueCount: Int
    let didRefreshIssuePayload: Bool
    let guidedRemainingCount: Int
    let cachedGuidedCount: Int
    let didRefreshGuidedCounts: Bool
}

enum CameraSideControlDecision: Equatable {
    case activeIssues(loading: Bool)
    case guided(loading: Bool)
    case coreChecklist
    case message(String)
    case none
}

protocol CameraSideControlRouting: Sendable {
    func decide(
        controlID: String,
        sessionType: SessionType,
        state: CameraSideControlState
    ) -> CameraSideControlDecision
}

struct CameraSideControlRouter: CameraSideControlRouting {
    func decide(
        controlID: String,
        sessionType: SessionType,
        state: CameraSideControlState
    ) -> CameraSideControlDecision {
        switch controlID {
        case "active_issues":
            if state.initialReferenceSyncPending {
                return .activeIssues(loading: true)
            }
            return state.cachedActiveIssueCount > 0 ||
                state.activeIssueCount > 0 ||
                !state.didRefreshIssuePayload
                ? .activeIssues(loading: false)
                : .message("No active flagged issues")
        case "guided":
            guard sessionType != .punchlistVisit else {
                return .message("No guided requirements")
            }
            if state.initialReferenceSyncPending {
                return .guided(loading: true)
            }
            return state.cachedGuidedCount > 0 ||
                state.guidedRemainingCount > 0 ||
                !state.didRefreshGuidedCounts
                ? .guided(loading: false)
                : .message("No guided photos")
        case "checklist":
            return sessionType == .punchlistVisit
                ? .message("Checklist is not available for Punchlist Visit")
                : .coreChecklist
        default:
            return .none
        }
    }
}
