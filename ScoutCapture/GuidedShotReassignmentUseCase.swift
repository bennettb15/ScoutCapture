import Foundation

struct GuidedShotReassignmentPlan {
    let rows: [GuidedShot]
}

struct GuidedShotReassignmentUseCase {
    let store: any GuidedSkipStore

    func prepare(
        propertyID: UUID,
        sessionID: UUID,
        sourceID: UUID,
        targetID: UUID
    ) throws -> GuidedShotReassignmentPlan? {
        let rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let reassigned = GuidedShotReassignmentPolicy.reassign(
            rows, sourceID: sourceID, targetID: targetID, sessionID: sessionID
        ) else { return nil }
        return GuidedShotReassignmentPlan(rows: reassigned)
    }

    func save(
        _ plan: GuidedShotReassignmentPlan,
        propertyID: UUID,
        sessionID: UUID
    ) throws {
        _ = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            plan.rows, propertyID: propertyID, activeSessionID: sessionID
        )
    }
}
