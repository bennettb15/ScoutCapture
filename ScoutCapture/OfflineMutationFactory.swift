import Foundation

// Builds the durable queue envelope while preserving the wire format and retry keys
// used by previously saved property and session mutations.
struct OfflineMutationFactory {
    static func property(
        propertyID: UUID,
        organizationID: UUID,
        updatedAt: Date,
        payload: QueuedPropertyMutationPayload
    ) throws -> OfflineQueuedMutation {
        OfflineQueuedMutation(
            entityType: "property",
            entityID: propertyID,
            organizationID: organizationID,
            propertyID: propertyID,
            sessionID: nil,
            operation: "upsert_property",
            payloadData: try JSONEncoder().encode(payload),
            idempotencyKey: [
                "property",
                organizationID.uuidString.lowercased(),
                propertyID.uuidString.lowercased(),
                String(updatedAt.timeIntervalSinceReferenceDate)
            ].joined(separator: ":")
        )
    }

    static func session(
        sessionID: UUID,
        propertyID: UUID,
        organizationID: UUID,
        startedAt: Date,
        status: String,
        shadowWriteTimestamp: Date,
        payload: QueuedSessionMutationPayload
    ) throws -> OfflineQueuedMutation {
        OfflineQueuedMutation(
            entityType: "session",
            entityID: sessionID,
            organizationID: organizationID,
            propertyID: propertyID,
            sessionID: sessionID,
            operation: "upsert_session",
            payloadData: try JSONEncoder().encode(payload),
            idempotencyKey: [
                "session",
                organizationID.uuidString.lowercased(),
                sessionID.uuidString.lowercased(),
                String(startedAt.timeIntervalSinceReferenceDate),
                status,
                String(shadowWriteTimestamp.timeIntervalSinceReferenceDate)
            ].joined(separator: ":")
        )
    }
}
