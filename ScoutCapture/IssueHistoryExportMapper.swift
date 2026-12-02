import Foundation

/// Maps observation audit events into the session JSON issue history format.
protocol IssueHistoryExportMapping {
    func exportHistoryEvent(_ event: ObservationHistoryEvent, observation: Observation) -> IssueHistoryEvent
}

struct IssueHistoryExportMapper: IssueHistoryExportMapping {
    func exportHistoryEvent(_ event: ObservationHistoryEvent, observation: Observation) -> IssueHistoryEvent {
        var type: String
        switch event.kind {
        case .created:
            type = "created"
        case .captured:
            type = "captured"
        case .retake:
            type = "retake"
        case .reclassified:
            type = "reclassify"
        case .resolved:
            type = "resolve"
        case .pendingReview:
            type = "pending_review"
        case .reopened:
            type = "reopened"
        case .reasonUpdated:
            type = "reason_updated"
        case .titleUpdated:
            type = "title_updated"
        }

        var details: [String: String] = [:]
        if let field = Self.trimmedNonEmpty(event.field) {
            details["field"] = field
        }
        if let before = Self.trimmedNonEmpty(event.beforeValue) {
            details[event.kind == .reasonUpdated ? "oldReason" : "beforeValue"] = before
        }
        if let after = Self.trimmedNonEmpty(event.afterValue) {
            details[event.kind == .reasonUpdated ? "newReason" : "afterValue"] = after
        }
        if let shotID = event.shotID?.uuidString {
            details["shotId"] = shotID
        }

        return IssueHistoryEvent(
            id: event.id,
            timestamp: event.timestamp,
            sessionId: event.sessionID,
            type: type,
            details: details
        )
    }


    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
