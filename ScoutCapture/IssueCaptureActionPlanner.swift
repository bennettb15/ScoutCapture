import Foundation

enum IssueCaptureRequest: Equatable {
    case select
    case retake
}

struct IssueCaptureFallback {
    let building: String
    let elevation: String
    let detailType: String
    let detailNote: String?
    let angleIndex: Int
}

struct IssueCapturePlan: Equatable {
    let issueID: UUID
    let retakeIssueID: UUID?
    let captureIntentSource: String
    let building: String
    let elevation: String
    let detailType: String
    let locationMode: String
    let trade: String?
    let detailNote: String?
    let priority: String?
    let angleIndex: Int
    let issueStatus: String
}

protocol IssueCaptureActionPlanning: Sendable {
    func plan(
        request: IssueCaptureRequest,
        observation: Observation,
        fallback: IssueCaptureFallback
    ) -> IssueCapturePlan
}

struct IssueCaptureActionPlanner: IssueCaptureActionPlanning {
    func plan(
        request: IssueCaptureRequest,
        observation: Observation,
        fallback: IssueCaptureFallback
    ) -> IssueCapturePlan {
        let building = trimmedNonEmpty(observation.building) ?? fallback.building
        let elevation = trimmedNonEmpty(observation.targetElevation) ?? fallback.elevation
        let detailType = trimmedNonEmpty(observation.detailType) ?? fallback.detailType
        let note = Observation.inferredCurrentReason(
            note: observation.currentReason ?? observation.note,
            statement: observation.statement
        ) ??
            trimmedNonEmpty(observation.resolutionStatement) ??
            trimmedNonEmpty(observation.previousReason) ??
            fallback.detailNote

        return IssueCapturePlan(
            issueID: observation.id,
            retakeIssueID: request == .retake ? observation.id : nil,
            captureIntentSource: request == .retake ? "retake" : "flagged",
            building: building,
            elevation: elevation,
            detailType: detailType,
            locationMode: elevation.caseInsensitiveCompare("Interior") == .orderedSame
                ? "Interior" : "Exterior",
            trade: observation.trade,
            detailNote: note,
            priority: observation.priority,
            angleIndex: max(1, fallback.angleIndex),
            issueStatus: observation.status.issueStatusValue
        )
    }

    private func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
