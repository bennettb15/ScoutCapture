import Foundation

/// The status shown by the camera while a property's cloud version is checked.
struct PropertyFreshnessSnapshot: Equatable {
    let propertyID: UUID
    let status: PropertyFreshnessStatus
    let checkedAt: Date
    let localUpdatedAt: Date?
    let remoteUpdatedAt: Date?
    let remoteRevision: Int64?
    let hasUnsyncedLocalPropertyWork: Bool
    let reason: String
}
