import Foundation

extension AppState: FlagDetailPersisting {
    func saveFlagReason(
        propertyID: UUID, observationID: UUID, sessionID: UUID?, reason: String
    ) -> Bool {
        updateFlagReason(
            propertyID: propertyID, observationID: observationID,
            sessionID: sessionID, reason: reason
        )
    }

    func saveFlagDetails(
        propertyID: UUID, observationID: UUID, sessionID: UUID?,
        reason: String, priority: String, trade: String?
    ) -> Bool {
        updateFlagDetails(
            propertyID: propertyID, observationID: observationID,
            sessionID: sessionID, reason: reason, priority: priority, trade: trade
        )
    }

    func syncFlagDetails(
        propertyID: UUID, observationID: UUID, reason: String,
        priority: String, trade: String?,
        previousPriority: String?, previousTrade: String?
    ) async -> Bool {
        await syncFlagDetailsToPortal(
            propertyID: propertyID, observationID: observationID,
            reason: reason, priority: priority, trade: trade,
            previousPriority: previousPriority, previousTrade: previousTrade
        )
    }
}
