import Foundation
import CryptoKit

struct PropertyListProjection {
    let allProperties: [Property]
    let visibleProperties: [Property]

    func project(
        validatedRecords: [PropertyListRecord],
        requestedOrganizationID: UUID
    ) throws -> (properties: [Property], fingerprint: String) {
        let normalizedRecords = try normalizedRemotePropertyRecordsForPayload(
            validatedRecords,
            requestedOrganizationID: requestedOrganizationID
        )
        let properties: [Property] = try normalizedRecords.map { record in
            let trimmedAddressLine1 = record.addressLine1.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedCity = record.city.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedState = record.state.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedPostalCode = record.postalCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let createdAt = try resolvedRemotePropertyCreatedAt(for: record)
            let locality = [trimmedCity, trimmedState]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            let localityWithPostalCode = [locality, trimmedPostalCode]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let address = [trimmedAddressLine1, localityWithPostalCode]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            return Property(
                id: record.id,
                orgId: record.orgID,
                folderId: normalizedRemotePropertyText(record.folderID),
                captureProfile: CaptureProfile(storedValue: record.captureProfile)
                    ?? allProperties.first(where: { $0.id == record.id })?.captureProfile,
                clientName: normalizedRemotePropertyText(record.clientName),
                clientPhone: normalizedRemotePropertyText(record.clientPhone),
                clientEmail: normalizedRemotePropertyText(record.clientEmail),
                name: record.name.trimmingCharacters(in: .whitespacesAndNewlines),
                address: address,
                street: trimmedAddressLine1,
                city: trimmedCity,
                state: trimmedState,
                zip: trimmedPostalCode,
                baselineSessionID: record.baselineSessionID,
                isArchived: record.isArchived,
                deletedAt: record.deletedAt,
                createdAt: createdAt,
                updatedAt: record.updatedAt
            )
        }.sorted(by: Self.propertyIsOrderedBefore)
        let fingerprint = try remotePropertyFingerprint(
            for: normalizedRecords,
            activeOrganizationID: requestedOrganizationID
        )
        return (properties, fingerprint)
    }

    private func normalizedRemotePropertyRecordsForPayload(
        _ records: [PropertyListRecord],
        requestedOrganizationID: UUID
    ) throws -> [PropertyListRecord] {
        let sortedRecords = records.sorted { lhs, rhs in
            lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
        }
        for record in sortedRecords {
            guard record.orgID == requestedOrganizationID else {
                throw RemotePropertyFetchError.orgScopeMismatch(
                    expected: requestedOrganizationID,
                    actual: record.orgID,
                    propertyID: record.id
                )
            }
            guard PropertyListUseCase.dateIsValid(record.updatedAt) else {
                PropertyListUseCase.logInvalidTimestamp(
                    kind: "updated_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: record.updatedAt
                )
                throw RemotePropertyFetchError.invalidUpdatedAt(record.id)
            }
            if let createdAt = record.createdAt,
               !PropertyListUseCase.dateIsValid(createdAt) {
                PropertyListUseCase.logInvalidTimestamp(
                    kind: "created_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: createdAt
                )
                throw RemotePropertyFetchError.invalidCreatedAt(record.id)
            }
            if let deletedAt = record.deletedAt,
               !PropertyListUseCase.dateIsValid(deletedAt) {
                PropertyListUseCase.logInvalidTimestamp(
                    kind: "deleted_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: deletedAt
                )
                throw RemotePropertyFetchError.invalidUpdatedAt(record.id)
            }
            _ = try resolvedRemotePropertyCreatedAt(for: record)
        }
        return sortedRecords
    }

    private func resolvedRemotePropertyCreatedAt(for record: PropertyListRecord) throws -> Date {
        if let createdAt = record.createdAt {
            return createdAt
        }
        if let localCreatedAt = allProperties.first(where: { $0.id == record.id })?.createdAt
            ?? visibleProperties.first(where: { $0.id == record.id })?.createdAt {
            print(
                "[RemotePropertyFetch] " +
                "outcome=used_local_createdAt_fallback " +
                "propertyID=\(record.id.uuidString) " +
                "orgID=\(record.orgID.uuidString)"
            )
            return localCreatedAt
        }
        throw RemotePropertyFetchError.missingLocalCreatedAtFallback(record.id)
    }

    private func normalizedRemotePropertyText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func remotePropertyFingerprint(
        for records: [PropertyListRecord],
        activeOrganizationID: UUID
    ) throws -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let normalizedRecords = records.sorted { lhs, rhs in
            lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
        }
        let joined = try normalizedRecords.map { record in
            [
                activeOrganizationID.uuidString.lowercased(),
                record.id.uuidString.lowercased(),
                record.orgID.uuidString.lowercased(),
                normalizedRemotePropertyText(record.folderID) ?? "",
                CaptureProfile(storedValue: record.captureProfile)?.rawValue ?? "",
                normalizedRemotePropertyText(record.clientName) ?? "",
                normalizedRemotePropertyText(record.clientEmail) ?? "",
                normalizedRemotePropertyText(record.clientPhone) ?? "",
                record.name.trimmingCharacters(in: .whitespacesAndNewlines),
                record.addressLine1.trimmingCharacters(in: .whitespacesAndNewlines),
                record.city.trimmingCharacters(in: .whitespacesAndNewlines),
                record.state.trimmingCharacters(in: .whitespacesAndNewlines),
                record.postalCode.trimmingCharacters(in: .whitespacesAndNewlines),
                record.baselineSessionID?.uuidString.lowercased() ?? "",
                record.isArchived ? "true" : "false",
                record.deletedAt.map { formatter.string(from: $0) } ?? "",
                formatter.string(from: try resolvedRemotePropertyCreatedAt(for: record)),
                formatter.string(from: record.updatedAt)
            ].joined(separator: "|")
        }.joined(separator: "\n")
        let digest = SHA256.hash(data: Data(joined.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func propertyIsOrderedBefore(_ lhs: Property, _ rhs: Property) -> Bool {
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if nameOrder != .orderedSame {
            return nameOrder == .orderedAscending
        }
        return lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
    }
}
