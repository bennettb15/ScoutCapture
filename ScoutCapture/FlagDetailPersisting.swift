import Foundation

/// Local flag edits and their background sync, independent of the UI screen.
protocol FlagDetailPersisting {
    func saveFlagReason(
        propertyID: UUID, observationID: UUID, sessionID: UUID?, reason: String
    ) -> Bool

    func saveFlagDetails(
        propertyID: UUID, observationID: UUID, sessionID: UUID?,
        reason: String, priority: String, trade: String?
    ) -> Bool

    func syncFlagDetails(
        propertyID: UUID, observationID: UUID, reason: String,
        priority: String, trade: String?,
        previousPriority: String?, previousTrade: String?
    ) async -> Bool
}
