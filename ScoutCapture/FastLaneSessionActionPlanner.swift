import Foundation

struct FastLaneSessionActionInput {
    let sessionType: SessionType
    let fullDocumentationMode: FullDocumentationMode
    let guidedRemainingCount: Int
    let flaggedRemainingCount: Int
    let currentSessionCaptureCount: Int
    let addedPhotoCount: Int
    let retakenPhotoCount: Int
    let isVerifyingClaim: Bool
    let isCaptureIntentArmed: Bool
    let isCompletionRunning: Bool
    let isComplete: Bool
    let isExiting: Bool
    let isSavingPhoto: Bool
    let isCameraCapturing: Bool
    let completionStatusText: String?
}

struct FastLaneSessionActionsSummary: Equatable {
    let guidedRemainingCount: Int
    let flaggedRemainingCount: Int
    let currentSessionCaptureCount: Int
    let addedPhotoCount: Int
    let retakenPhotoCount: Int
    let sessionType: SessionType
    let fullDocumentationMode: FullDocumentationMode
    let canComplete: Bool
    let isComplete: Bool
    let disabledReason: String?

    var isPunchlistVisit: Bool { sessionType == .punchlistVisit }
    var isFullDocumentationFollowUp: Bool {
        sessionType == .fullDocumentation && fullDocumentationMode == .followUp
    }
    var hasCaptures: Bool { currentSessionCaptureCount > 0 }
    var exportActionTitle: String {
        sessionType == .punchlistVisit ? "Complete Punchlist" : "Complete Session"
    }
    var exitActionTitle: String { hasCaptures ? "Exit as Draft" : "Exit" }
    var isExportActionEnabled: Bool { canComplete && !isComplete }
}

protocol FastLaneSessionActionPlanning {
    func plan(_ input: FastLaneSessionActionInput) -> FastLaneSessionActionsSummary
}

struct FastLaneSessionActionPlanner: FastLaneSessionActionPlanning {
    func plan(_ input: FastLaneSessionActionInput) -> FastLaneSessionActionsSummary {
        let isFollowUp = input.sessionType == .fullDocumentation &&
            input.fullDocumentationMode == .followUp
        let hasChecklistDebt = input.sessionType != .punchlistVisit &&
            input.fullDocumentationMode != .followUp &&
            (input.guidedRemainingCount > 0 || input.flaggedRemainingCount > 0)
        let canComplete = input.currentSessionCaptureCount > 0 &&
            !input.isVerifyingClaim &&
            !hasChecklistDebt &&
            !(input.fullDocumentationMode == .followUp && input.isCaptureIntentArmed) &&
            !input.isCompletionRunning &&
            !input.isComplete &&
            !input.isExiting &&
            !input.isSavingPhoto &&
            !input.isCameraCapturing

        return FastLaneSessionActionsSummary(
            guidedRemainingCount: isFollowUp ? 0 : input.guidedRemainingCount,
            flaggedRemainingCount: isFollowUp ? 0 : input.flaggedRemainingCount,
            currentSessionCaptureCount: input.currentSessionCaptureCount,
            addedPhotoCount: input.addedPhotoCount,
            retakenPhotoCount: input.retakenPhotoCount,
            sessionType: input.sessionType,
            fullDocumentationMode: input.fullDocumentationMode,
            canComplete: canComplete,
            isComplete: input.isComplete,
            disabledReason: disabledReason(input, hasChecklistDebt: hasChecklistDebt)
        )
    }

    private func disabledReason(
        _ input: FastLaneSessionActionInput,
        hasChecklistDebt: Bool
    ) -> String? {
        if input.isComplete { return "Session already completed." }
        if input.isCompletionRunning {
            return input.completionStatusText ?? "Completion is already running."
        }
        if input.isExiting { return "Session is closing." }
        if input.isSavingPhoto || input.isCameraCapturing {
            return "Complete is disabled while the current photo is saving."
        }
        if input.fullDocumentationMode == .followUp && input.isCaptureIntentArmed {
            return "Capture or cancel the selected photo before completing this Follow-Up."
        }
        if input.currentSessionCaptureCount == 0 {
            let qualifier = input.sessionType == .punchlistVisit ? "new photo" : "photo"
            let action = input.sessionType == .punchlistVisit ? "Complete Punchlist" : "Complete Session"
            return "\(action) is disabled until at least one \(qualifier) is captured."
        }
        if hasChecklistDebt {
            var parts: [String] = []
            if input.flaggedRemainingCount > 0 {
                parts.append("\(input.flaggedRemainingCount) flagged")
            }
            if input.guidedRemainingCount > 0 {
                parts.append("\(input.guidedRemainingCount) guided")
            }
            return "Complete is disabled until remaining \(parts.joined(separator: ", ")) items are handled."
        }
        return nil
    }
}
