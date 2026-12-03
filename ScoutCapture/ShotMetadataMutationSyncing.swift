import Foundation

/// Schedules persistence of a shot metadata change without naming the backend in UI code.
protocol ShotMetadataMutationSyncing {
    func scheduleShotMetadataMutationSync(
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        reason: String
    )
}
