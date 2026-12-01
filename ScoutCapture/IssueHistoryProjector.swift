import Foundation

struct IssueHistoryDisplayEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let timestamp: Date
    let previousReason: String?
    let currentReason: String?
}

struct IssueHistoryProjection: Equatable {
    let priority: String
    let trade: String
    let currentReason: String?
    let events: [IssueHistoryDisplayEvent]
}

protocol IssueHistoryProjecting: Sendable {
    func project(
        observation: Observation,
        preferredTrades: [String]
    ) -> IssueHistoryProjection
}

struct IssueHistoryProjector: IssueHistoryProjecting {
    func project(
        observation: Observation,
        preferredTrades: [String]
    ) -> IssueHistoryProjection {
        let raw = observation.historyEvents.sorted {
            if $0.timestamp == $1.timestamp {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.timestamp < $1.timestamp
        }
        var latestReasonByShotID: [UUID: ObservationHistoryEvent] = [:]
        for event in raw where event.kind == .reasonUpdated {
            if let shotID = event.shotID { latestReasonByShotID[shotID] = event }
        }
        var display: [IssueHistoryDisplayEvent] = []
        let created = raw.first(where: { $0.kind == .created })
        if let created {
            display.append(IssueHistoryDisplayEvent(
                id: created.id.uuidString,
                title: "Created",
                timestamp: created.timestamp,
                previousReason: nil,
                currentReason: created.afterValue
            ))
        }
        let captureShotIDs = Set(raw.compactMap { event -> UUID? in
            (event.kind == .captured || event.kind == .retake) ? event.shotID : nil
        })
        for reason in raw where reason.kind == .reasonUpdated {
            // A reason edit made without a new photo is its own history entry.
            // Capture-linked edits remain attached to their photo below.
            if let shotID = reason.shotID, captureShotIDs.contains(shotID) { continue }
            display.append(IssueHistoryDisplayEvent(
                id: reason.id.uuidString,
                title: "Reason Updated",
                timestamp: reason.timestamp,
                previousReason: reason.beforeValue,
                currentReason: reason.afterValue
            ))
        }
        for capture in raw where capture.kind == .captured || capture.kind == .retake {
            if let created,
               capture.timestamp == created.timestamp,
               capture.shotID == created.shotID {
                continue
            }
            let reason = capture.shotID.flatMap { latestReasonByShotID[$0] }
            display.append(IssueHistoryDisplayEvent(
                id: capture.id.uuidString,
                title: "Follow-Up Captured",
                timestamp: capture.timestamp,
                previousReason: reason?.beforeValue,
                currentReason: reason?.afterValue
            ))
        }
        display.sort {
            if $0.timestamp == $1.timestamp { return $0.id < $1.id }
            return $0.timestamp > $1.timestamp
        }
        return IssueHistoryProjection(
            priority: normalizedPriority(observation.priority),
            trade: canonicalTrade(observation.trade, preferredTrades: preferredTrades),
            currentReason: Observation.inferredCurrentReason(
                note: observation.currentReason ?? observation.note,
                statement: observation.statement
            ),
            events: display
        )
    }

    private func normalizedPriority(_ value: String?) -> String {
        switch value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "low": return "Low"
        case "medium": return "Medium"
        case "high": return "High"
        case "critical": return "Critical"
        default: return ""
        }
    }

    private func canonicalTrade(_ value: String?, preferredTrades: [String]) -> String {
        let trimmed = (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let key = trimmed.lowercased()
        guard !key.isEmpty else { return "" }
        if let preferred = preferredTrades.first(where: {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }) {
            return preferred.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }
}
