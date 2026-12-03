import Foundation

struct SessionActionsSummary {
    let guidedRemainingCount: Int
    let flaggedRemainingCount: Int
    let hasBaseline: Bool
    let currentSessionCaptureCount: Int
    let addedPhotoCount: Int
    let retakenPhotoCount: Int
    let isSessionSealed: Bool
    let firstDeliveredAt: Date?
    let reExportExpiresAt: Date?
    var reExportEligibleNow: Bool
    let sessionType: SessionType
    let fullDocumentationMode: FullDocumentationMode
    let hasPendingSelectedPhoto: Bool

    var isPunchlistVisit: Bool {
        sessionType == .punchlistVisit
    }

    var isFullDocumentationFollowUp: Bool {
        sessionType == .fullDocumentation && fullDocumentationMode == .followUp
    }

    var isCompletionEligible: Bool {
        SessionCompletionPolicy.canComplete(
            sessionType: sessionType,
            fullDocumentationMode: fullDocumentationMode,
            hasBaseline: hasBaseline,
            guidedRemainingCount: guidedRemainingCount,
            flaggedRemainingCount: flaggedRemainingCount,
            currentSessionCaptureCount: currentSessionCaptureCount,
            hasPendingSelectedPhoto: hasPendingSelectedPhoto
        )
    }

    var hasCaptures: Bool {
        currentSessionCaptureCount > 0
    }

    var hasOutstandingChecklistItems: Bool {
        SessionCompletionPolicy.hasOutstandingChecklistItems(
            sessionType: sessionType,
            fullDocumentationMode: fullDocumentationMode,
            guidedRemainingCount: guidedRemainingCount,
            flaggedRemainingCount: flaggedRemainingCount
        )
    }

    var canSealNow: Bool {
        if hasBaseline || fullDocumentationMode == .followUp { return isCompletionEligible }
        return currentSessionCaptureCount > 0
    }

    var isSealedNotDelivered: Bool {
        isSessionSealed && firstDeliveredAt == nil
    }

    var exportActionTitle: String {
        SessionCompletionPolicy.actionTitle(sessionType: sessionType)
    }

    var exitActionTitle: String {
        hasCaptures ? "Exit as Draft" : "Exit"
    }

    var isExportActionEnabled: Bool {
        if hasOutstandingChecklistItems { return false }
        if isSealedNotDelivered { return true }
        if isSessionSealed && firstDeliveredAt != nil {
            return false
        }
        return canSealNow
    }

    var isExportLaterEnabled: Bool {
        if hasOutstandingChecklistItems { return false }
        return !isSessionSealed && canSealNow
    }

    var exportDisabledReason: String? {
        if isSessionSealed && firstDeliveredAt != nil && !reExportEligibleNow {
            return "Re export window expired."
        }
        if isSessionSealed && firstDeliveredAt != nil {
            return "Use Re-export from the home screen for a manual ZIP."
        }
        if canSealNow {
            return nil
        }
        if isPunchlistVisit && currentSessionCaptureCount == 0 {
            return "Complete Punchlist is disabled until at least one new photo is captured."
        }
        if fullDocumentationMode == .followUp {
            if hasPendingSelectedPhoto {
                return "Capture or cancel the selected photo before completing this Follow-Up."
            }
            return hasBaseline
                ? "Complete Session is disabled until at least one new or retaken photo is captured."
                : "Follow-Up is available after a completed Full Documentation session."
        }
        if !hasBaseline && currentSessionCaptureCount == 0 {
            return "Complete Session is disabled until at least one photo is captured."
        }
        if !hasBaseline {
            return "\(exportActionTitle) is disabled until at least one photo is captured."
        }
        return "Complete Session is disabled until all guided and flagged items are complete."
    }
}
