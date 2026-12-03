import Foundation

struct FlaggedCaptureClassification {
    let issueStatus: String
    let captureKind: String
    let firstCaptureKind: String

    static func classify(
        status: Observation.Status,
        isNewIssue: Bool,
        isRetake: Bool,
        isFollowUp: Bool
    ) -> FlaggedCaptureClassification {
        let activeStatus = Observation.Status.active.issueStatusValue
        let currentStatus = status.issueStatusValue
        let kind: String
        let issueStatus: String

        if status == .pendingReview || status == .resolved {
            kind = "resolved_capture"
            issueStatus = currentStatus
        } else if isNewIssue {
            kind = "captured"
            issueStatus = activeStatus
        } else if isRetake {
            kind = "retake"
            issueStatus = activeStatus
        } else if isFollowUp {
            kind = "follow_up_capture"
            issueStatus = currentStatus
        } else {
            kind = "reference"
            issueStatus = currentStatus
        }

        return FlaggedCaptureClassification(
            issueStatus: issueStatus,
            captureKind: kind,
            firstCaptureKind: "captured"
        )
    }
}
