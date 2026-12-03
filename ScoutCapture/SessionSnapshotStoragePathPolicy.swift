import Foundation

/// Storage key convention for snapshot payload objects.
struct SessionSnapshotStoragePathPolicy {
    nonisolated static func path(
        orgID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        snapshotKind: AppState.SessionSnapshotKind,
        snapshotID: UUID
    ) -> String {
        [
            "orgs/\(orgID.uuidString.lowercased())",
            "properties/\(propertyID.uuidString.lowercased())",
            "sessions/\(sessionID.uuidString.lowercased())",
            "snapshots/\(snapshotKind.rawValue)",
            "\(snapshotID.uuidString.lowercased()).json"
        ].joined(separator: "/")
    }
}
