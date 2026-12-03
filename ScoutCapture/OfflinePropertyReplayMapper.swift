import Foundation

struct OfflinePropertyReplayMapper {
    static func property(
        from payload: SupabasePropertyPayload,
        queueItem: OfflineQueuedMutation
    ) -> Property {
        Property(
            id: payload.id,
            orgId: queueItem.organizationID,
            folderId: nil,
            captureProfile: CaptureProfile(storedValue: payload.captureProfile),
            clientName: nil,
            clientPhone: nil,
            clientEmail: nil,
            name: payload.name,
            address: payload.addressLine1,
            street: payload.addressLine1,
            city: payload.city,
            state: payload.state,
            zip: payload.postalCode,
            baselineSessionID: nil,
            isArchived: payload.isArchived,
            createdAt: queueItem.createdAt,
            updatedAt: queueItem.updatedAt
        )
    }

    static func canonicalPayload(
        from payload: SupabasePropertyPayload,
        queueItem: OfflineQueuedMutation
    ) -> QueuedPropertyMutationPayload {
        QueuedPropertyMutationPayload(
            property: SupabasePropertyPayload(
                id: queueItem.entityID,
                orgID: queueItem.organizationID,
                captureProfile: payload.captureProfile,
                clientName: payload.clientName,
                clientEmail: payload.clientEmail,
                clientPhone: payload.clientPhone,
                name: payload.name,
                addressLine1: payload.addressLine1,
                city: payload.city,
                state: payload.state,
                postalCode: payload.postalCode,
                isArchived: payload.isArchived
            )
        )
    }
}
