import Foundation

/// Projects the current issue and Guided rows for the camera side panels.
struct FastRuntimeSideControlProjector {
    nonisolated static func projectCurrentRows(
        observations: [Observation],
        guidedRows: [GuidedShot],
        otherDraftShotIDs: Set<UUID>,
        priorPayload: FastRuntimeSideControlPayload,
        currentSessionID: UUID?,
        includeGuided: Bool
    ) -> FastRuntimeSideControlPayload {
        let active = observations
            .sorted { lhs, rhs in
                if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            .filter { $0.appearsInFieldIssueList(currentSessionID: currentSessionID) }
        guard includeGuided else {
            return FastRuntimeSideControlPayload(
                resolutionRequiredObservations: [], activeObservations: active,
                guidedShots: [], retiredGuidedShots: []
            )
        }
        let rows = guidedRows
            .filter { row in
                guard let shotID = row.shot?.id else { return true }
                return !otherDraftShotIDs.contains(shotID)
            }
            .sorted { lhs, rhs in
                let lhsTitle = lhs.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let rhsTitle = rhs.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if lhsTitle != rhsTitle {
                    return lhsTitle.localizedCaseInsensitiveCompare(rhsTitle) == .orderedAscending
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        let previousRetiredByID = priorPayload.retiredGuidedShots.reduce(into: [UUID: GuidedShot]()) {
            $0[$1.id] = $1
        }
        return FastRuntimeSideControlPayload(
            resolutionRequiredObservations: [],
            activeObservations: active,
            guidedShots: rows.filter { !$0.isRetired && $0.status != .retired },
            retiredGuidedShots: rows.filter { $0.isRetired || $0.status == .retired }
                .map { current in
                    var row = current
                    if let previous = previousRetiredByID[current.id] {
                        row.shot = row.shot ?? previous.shot
                        row.referenceImagePath = row.referenceImagePath ?? previous.referenceImagePath
                        row.referenceImageLocalIdentifier = row.referenceImageLocalIdentifier
                            ?? previous.referenceImageLocalIdentifier
                    }
                    return row
                }
        )
    }
}
