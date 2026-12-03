import Foundation

struct GuidedShotLabelEditUseCase {
    let store: any GuidedSkipStore

    func update(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        detailLabel: String
    ) throws -> Bool {
        var rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }),
              let updated = GuidedShotLabelEditPolicy.update(
                  rows[index], detailLabel: detailLabel, sessionID: sessionID
              ) else { return false }
        rows[index] = updated
        _ = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows, propertyID: propertyID, activeSessionID: sessionID
        )
        return true
    }
}
