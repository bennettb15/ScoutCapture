import Foundation

protocol GuidedLifecycleStoring {
    var currentActorUserID: UUID? { get }

    func retireGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID,
        reason: String, retiredByUserID: UUID?
    ) throws -> GuidedShot

    func restoreGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID
    ) throws -> GuidedShot

    func scheduleGuidedLifecycleWrite(
        propertyID: UUID, sessionID: UUID, guidedShot: GuidedShot, reason: String
    )
}

struct GuidedLifecycleUseCase {
    let store: any GuidedLifecycleStoring

    func retire(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID, reason: String
    ) throws -> GuidedShot {
        let retired = try store.retireGuidedShot(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: guidedShotID, reason: reason,
            retiredByUserID: store.currentActorUserID
        )
        store.scheduleGuidedLifecycleWrite(
            propertyID: propertyID, sessionID: sessionID,
            guidedShot: retired, reason: "guided_lifecycle_retire"
        )
        return retired
    }

    func restore(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID
    ) throws -> GuidedShot {
        let restored = try store.restoreGuidedShot(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: guidedShotID
        )
        store.scheduleGuidedLifecycleWrite(
            propertyID: propertyID, sessionID: sessionID,
            guidedShot: restored, reason: "guided_lifecycle_restore"
        )
        return restored
    }
}
