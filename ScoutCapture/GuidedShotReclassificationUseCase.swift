import Foundation

protocol GuidedShotReclassificationStore: GuidedSkipStore, ShotLocationMetadataStoring {}

struct GuidedShotReclassificationUseCase {
    let store: any GuidedShotReclassificationStore

    func reclassify(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        building: String,
        elevation: String,
        detailType: String
    ) throws -> Bool {
        let rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let result = GuidedShotReclassificationPolicy.reclassify(
            rows,
            guidedShotID: guidedShotID,
            building: building,
            elevation: elevation,
            detailType: detailType,
            sessionID: sessionID
        ) else { return false }

        _ = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            result.shots, propertyID: propertyID, activeSessionID: sessionID
        )
        if let shotID = result.updatedShot.shot?.id {
            ShotLocationReclassificationUseCase(store: store).apply(
                propertyID: propertyID,
                shotID: shotID,
                building: result.building,
                elevation: result.elevation,
                detailType: result.detailType,
                angleIndex: result.angleIndex,
                isGuided: true,
                issueID: nil,
                issueStatus: nil,
                captureKind: nil
            )
        }
        return true
    }
}
