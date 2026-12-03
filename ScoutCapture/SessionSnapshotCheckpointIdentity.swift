import Foundation

/// Stable identity for a completed session checkpoint across queued attempts and status updates.
struct SessionSnapshotCheckpointIdentity {
    static func key(session: Session, triggerSource: String) -> String {
        let formatter = ISO8601DateFormatter()
        let endedAt = session.endedAt.map { formatter.string(from: $0) } ?? "no-ended-at"
        let exportedAt = session.exportedAt.map { formatter.string(from: $0) } ?? "no-exported-at"
        let firstDeliveredAt = session.firstDeliveredAt.map { formatter.string(from: $0) } ?? "no-first-delivered-at"
        let sealedState = session.isSealed ? "sealed" : "unsealed"
        let parts: [String] = [
            session.propertyID.uuidString.lowercased(),
            session.id.uuidString.lowercased(),
            triggerSource,
            session.status.rawValue,
            sealedState,
            endedAt,
            exportedAt,
            firstDeliveredAt
        ]
        return parts.joined(separator: "|")
    }
}
