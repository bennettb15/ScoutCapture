import Foundation

enum GuidedShotReassignmentPolicy {
    static func reassign(
        _ guidedShots: [GuidedShot],
        sourceID: UUID,
        targetID: UUID,
        sessionID: UUID,
        now: Date = Date()
    ) -> [GuidedShot]? {
        guard sourceID != targetID,
              let sourceIndex = guidedShots.firstIndex(where: { $0.id == sourceID }),
              let targetIndex = guidedShots.firstIndex(where: { $0.id == targetID }) else {
            return nil
        }

        var updated = guidedShots
        let sourceShot = updated[sourceIndex].shot
        let sourceCompleted = updated[sourceIndex].isCompleted
        let sourceReferenceID = updated[sourceIndex].referenceImageLocalIdentifier
        let sourceReferencePath = updated[sourceIndex].referenceImagePath

        updated[targetIndex].shot = sourceShot
        updated[targetIndex].isCompleted = sourceCompleted
        updated[targetIndex].skipReason = nil
        updated[targetIndex].skipReasonNote = nil
        updated[targetIndex].skipSessionID = nil
        if let sourceShot {
            updated[targetIndex].referenceImageLocalIdentifier = sourceShot.imageLocalIdentifier ?? sourceReferenceID
            updated[targetIndex].referenceImagePath = sourceShot.imageLocalIdentifier ?? sourceReferencePath
        }
        updated[targetIndex].reassignedFromGuidedShotID = sourceID
        updated[targetIndex].reassignedAt = now
        updated[targetIndex].reassignedInSessionID = sessionID

        updated[sourceIndex].shot = nil
        updated[sourceIndex].isCompleted = false
        updated[sourceIndex].skipReason = nil
        updated[sourceIndex].skipReasonNote = nil
        updated[sourceIndex].skipSessionID = nil
        updated[sourceIndex].reassignedToGuidedShotID = targetID
        updated[sourceIndex].reassignedAt = now
        updated[sourceIndex].reassignedInSessionID = sessionID
        return updated
    }
}
