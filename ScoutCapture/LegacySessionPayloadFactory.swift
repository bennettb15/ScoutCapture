import Foundation

struct LegacySessionPayloadFactory {
    static func make(
        sessionID: UUID,
        propertyID: UUID,
        organizationID: UUID,
        property: Property?,
        metadata: SessionMetadata,
        session: Session?,
        updatedBy: UUID?,
        lockedByUserID: UUID?,
        lockedByDeviceID: String?,
        lockedAt: Date?,
        coordinationTier1Snapshot: String?
    ) -> SupabaseSessionPayload {
        SupabaseSessionPayload(
            id: sessionID,
            orgID: organizationID,
            propertyID: propertyID,
            title: normalizedText(metadata.propertyNameAtCapture ?? property?.name),
            status: metadata.status.rawValue,
            startedAt: metadata.startedAt.ISO8601Format(),
            completedAt: metadata.endedAt?.ISO8601Format(),
            exportedAt: metadata.exportedAt?.ISO8601Format(),
            isSealed: metadata.isSealed,
            firstDeliveredAt: metadata.firstDeliveredAt?.ISO8601Format(),
            reExportExpiresAt: metadata.reExportExpiresAt?.ISO8601Format(),
            captureProfile: session?.captureProfile?.rawValue ?? metadata.captureProfile ?? property?.captureProfile?.rawValue,
            updatedBy: updatedBy,
            lockedByUserID: lockedByUserID,
            lockedByDeviceID: normalizedText(lockedByDeviceID),
            lockedAt: lockedAt?.ISO8601Format(),
            coordinationTier1Snapshot: coordinationTier1Snapshot
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
