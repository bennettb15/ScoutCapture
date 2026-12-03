import Foundation

struct ActiveIssueListUseCase {
    let reader: any CapturedIssueObservationReading

    func load(
        propertyID: UUID,
        currentSessionID: UUID?,
        currentSessionStart: Date?,
        portalReconciliationInProgress: Bool
    ) throws -> ActiveIssueListSnapshot {
        let observations = try reader.cameraObservations(propertyID: propertyID)
        return ActiveIssueListPolicy().snapshot(
            from: observations,
            currentSessionID: currentSessionID,
            currentSessionStart: currentSessionStart,
            portalReconciliationInProgress: portalReconciliationInProgress
        )
    }
}
