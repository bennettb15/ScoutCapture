import Foundation

protocol GuidedSkipStore: GuidedChecklistPersisting {
    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot]
}

struct GuidedSkipUseCase {
    let store: any GuidedSkipStore

    func markSkipped(
        guidedShotID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        reason: SkipReason,
        otherNote: String?
    ) throws -> Bool {
        var rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        rows[index].skipReason = reason
        rows[index].skipReasonNote = reason == .other
            ? otherNote?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        rows[index].skipSessionID = sessionID
        rows[index].isCompleted = false
        rows[index].shot = nil
        _ = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows, propertyID: propertyID, activeSessionID: sessionID
        )
        return true
    }

    func undoSkip(guidedShotID: UUID, propertyID: UUID, sessionID: UUID?) throws -> Bool {
        var rows = try store.cameraGuidedShots(propertyID: propertyID)
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        rows[index].skipReason = nil
        rows[index].skipReasonNote = nil
        rows[index].skipSessionID = nil
        _ = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows, propertyID: propertyID, activeSessionID: sessionID
        )
        return true
    }
}
