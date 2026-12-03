import Foundation

struct LegacyPropertyPayloadFactory {
    static func make(
        propertyID: UUID,
        organizationID: UUID,
        property: Property?,
        metadata: SessionMetadata?,
        updatedBy: UUID?
    ) -> SupabasePropertyPayload {
        let propertyName = normalizedText(
            property?.name ?? metadata?.propertyNameAtCapture
        ) ?? "Property \(propertyID.uuidString)"

        return SupabasePropertyPayload(
            id: propertyID,
            orgID: organizationID,
            captureProfile: property?.captureProfile?.rawValue,
            clientName: normalizedText(property?.clientName),
            clientEmail: normalizedText(property?.clientEmail),
            clientPhone: normalizedText(property?.clientPhone),
            name: propertyName,
            addressLine1: normalizedText(property?.street ?? metadata?.propertyStreetAtCapture),
            city: normalizedText(property?.city ?? metadata?.propertyCityAtCapture),
            state: normalizedText(property?.state ?? metadata?.propertyStateAtCapture),
            postalCode: normalizedText(property?.zip ?? metadata?.propertyZipAtCapture),
            isArchived: property?.isArchived ?? false,
            updatedBy: updatedBy
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
