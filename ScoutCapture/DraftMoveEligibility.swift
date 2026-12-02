import Foundation

/// Decides whether a saved draft may offer an explicit move to this device.
protocol DraftMoveEligibilityChecking {
    func canMove(
        record: PropertyStatusSnapshot,
        organizationID: UUID,
        actorID: UUID,
        deviceID: String
    ) -> Bool
}

struct SavedDraftMoveEligibility: DraftMoveEligibilityChecking {
    func canMove(
        record: PropertyStatusSnapshot,
        organizationID: UUID,
        actorID: UUID,
        deviceID: String
    ) -> Bool {
        guard let ownerDeviceID = record.ownerDeviceID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !ownerDeviceID.isEmpty else { return false }
        return record.orgID == organizationID && record.status == .draft &&
            record.draftSessionID != nil &&
            (record.ownerUserID ?? record.updatedBy) == actorID &&
            ownerDeviceID != deviceID
    }
}
