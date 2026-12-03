import Foundation

struct GuidedCapturedRowUseCase {
    let store: any GuidedSkipStore

    func apply(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        shot: Shot,
        referenceImagePath: String?,
        expectedRetakeShotID: UUID?,
        capturedInCurrentSession: (Shot?) -> Bool
    ) throws -> GuidedCaptureRowResult? {
        let rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let applied = GuidedCaptureRowPolicy.apply(
            to: rows,
            guidedShotID: guidedShotID,
            shot: shot,
            referenceImagePath: referenceImagePath,
            expectedRetakeShotID: expectedRetakeShotID,
            capturedInCurrentSession: capturedInCurrentSession
        ) else { return nil }
        let saved = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            applied.rows, propertyID: propertyID, activeSessionID: sessionID
        )
        return GuidedCaptureRowResult(rows: saved, isRetake: applied.isRetake)
    }
}
