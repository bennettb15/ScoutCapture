import Foundation

enum SessionCompletionPolicy {
    nonisolated static func hasOutstandingChecklistItems(
        sessionType: SessionType,
        fullDocumentationMode: FullDocumentationMode = .completeCapture,
        guidedRemainingCount: Int,
        flaggedRemainingCount: Int
    ) -> Bool {
        if sessionType == .punchlistVisit || fullDocumentationMode == .followUp {
            // Open issues carry forward on a focused visit.
            return false
        }
        return guidedRemainingCount > 0 || flaggedRemainingCount > 0
    }

    nonisolated static func canComplete(
        sessionType: SessionType,
        fullDocumentationMode: FullDocumentationMode = .completeCapture,
        hasBaseline: Bool,
        guidedRemainingCount: Int,
        flaggedRemainingCount: Int,
        currentSessionCaptureCount: Int,
        hasPendingSelectedPhoto: Bool = false
    ) -> Bool {
        if sessionType == .punchlistVisit {
            return currentSessionCaptureCount > 0
        }
        if fullDocumentationMode == .followUp {
            return !hasPendingSelectedPhoto && hasBaseline && currentSessionCaptureCount > 0
        }
        return hasBaseline && guidedRemainingCount == 0 && flaggedRemainingCount == 0
    }

    nonisolated static func actionTitle(sessionType: SessionType) -> String {
        sessionType == .punchlistVisit ? "Complete Punchlist" : "Complete Session"
    }
}
