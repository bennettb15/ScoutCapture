import Foundation

enum RemotePropertyFetchError: LocalizedError {
    case missingRepository
    case missingActiveOrganization
    case timedOut
    case emptyResponseRejected(localCacheCount: Int)
    case orgScopeMismatch(expected: UUID, actual: UUID, propertyID: UUID)
    case duplicatePropertyID(UUID)
    case invalidPropertyName(UUID)
    case invalidAddressLine1(UUID)
    case invalidCity(UUID)
    case invalidState(UUID)
    case invalidPostalCode(UUID)
    case invalidUpdatedAt(UUID)
    case invalidCreatedAt(UUID)
    case missingLocalCreatedAtFallback(UUID)

    var errorDescription: String? {
        switch self {
        case .missingRepository:
            return "Property repository is unavailable for remote property fetch."
        case .missingActiveOrganization:
            return "An active organization is required for remote property fetch."
        case .timedOut:
            return "Remote property fetch timed out after 3 seconds."
        case let .emptyResponseRejected(localCacheCount):
            return "Rejected empty remote property response because local cache contains \(localCacheCount) records."
        case let .orgScopeMismatch(expected, actual, propertyID):
            return "Rejected remote property \(propertyID.uuidString) because org scope \(actual.uuidString) did not match active org \(expected.uuidString)."
        case let .duplicatePropertyID(propertyID):
            return "Rejected remote property response because duplicate property ID \(propertyID.uuidString) was detected."
        case let .invalidPropertyName(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because name was empty."
        case let .invalidAddressLine1(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because address_line1 was empty."
        case let .invalidCity(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because city was empty."
        case let .invalidState(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because state was empty."
        case let .invalidPostalCode(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because postal_code was empty."
        case let .invalidUpdatedAt(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because updated_at was invalid or unexpected."
        case let .invalidCreatedAt(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because created_at was invalid or unexpected."
        case let .missingLocalCreatedAtFallback(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because created_at was null and no local createdAt fallback existed."
        }
    }
}

struct PropertyListUseCase {
    let repository: any PropertyListRepository

    func fetch(organizationID: UUID) async throws -> [PropertyListRecord] {
        try await withThrowingTaskGroup(of: [PropertyListRecord].self) { group in
            group.addTask {
                try await repository.fetchProperties(organizationID: organizationID)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: 3_000_000_000)
                throw RemotePropertyFetchError.timedOut
            }
            guard let firstResult = try await group.next() else {
                throw RemotePropertyFetchError.timedOut
            }
            group.cancelAll()
            return firstResult
        }
    }

    func load(
        organizationID: UUID,
        localCacheCount: Int,
        propertyScoped: Bool
    ) async throws -> [PropertyListRecord] {
        let records = try await fetch(organizationID: organizationID)
        return try validate(
            records: records,
            localCacheCount: localCacheCount,
            activeOrganizationID: organizationID,
            propertyScoped: propertyScoped
        )
    }

    func validate(
        records: [PropertyListRecord],
        localCacheCount: Int,
        activeOrganizationID: UUID,
        propertyScoped: Bool
    ) throws -> [PropertyListRecord] {
        if localCacheCount > 0 &&
            records.isEmpty &&
            !propertyScoped {
            throw RemotePropertyFetchError.emptyResponseRejected(localCacheCount: localCacheCount)
        }

        var seenIDs = Set<UUID>()
        for record in records {
            let trimmedName = record.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedAddressLine1 = record.addressLine1.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedCity = record.city.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedState = record.state.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedPostalCode = record.postalCode.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw RemotePropertyFetchError.invalidPropertyName(record.id)
            }
            guard !trimmedAddressLine1.isEmpty else {
                throw RemotePropertyFetchError.invalidAddressLine1(record.id)
            }
            guard !trimmedCity.isEmpty else {
                throw RemotePropertyFetchError.invalidCity(record.id)
            }
            guard !trimmedState.isEmpty else {
                throw RemotePropertyFetchError.invalidState(record.id)
            }
            guard !trimmedPostalCode.isEmpty else {
                throw RemotePropertyFetchError.invalidPostalCode(record.id)
            }
            guard record.orgID == activeOrganizationID else {
                throw RemotePropertyFetchError.orgScopeMismatch(
                    expected: activeOrganizationID,
                    actual: record.orgID,
                    propertyID: record.id
                )
            }
            guard seenIDs.insert(record.id).inserted else {
                throw RemotePropertyFetchError.duplicatePropertyID(record.id)
            }
            guard Self.dateIsValid(record.updatedAt) else {
                Self.logInvalidTimestamp(
                    kind: "updated_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: record.updatedAt
                )
                throw RemotePropertyFetchError.invalidUpdatedAt(record.id)
            }
            if let createdAt = record.createdAt,
               !Self.dateIsValid(createdAt) {
                Self.logInvalidTimestamp(
                    kind: "created_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: createdAt
                )
                throw RemotePropertyFetchError.invalidCreatedAt(record.id)
            }
            if let deletedAt = record.deletedAt,
               !Self.dateIsValid(deletedAt) {
                Self.logInvalidTimestamp(
                    kind: "deleted_at",
                    propertyID: record.id,
                    orgID: record.orgID,
                    value: deletedAt
                )
                throw RemotePropertyFetchError.invalidUpdatedAt(record.id)
            }
        }

        return records
    }

    static func dateIsValid(_ value: Date) -> Bool {
        let interval = value.timeIntervalSince1970
        guard interval.isFinite else { return false }
        guard interval > 0 else { return false }
        let minimum = Date(timeIntervalSince1970: 946684800) // 2000-01-01T00:00:00Z
        let maximum = Date(timeIntervalSince1970: 4_102_444_800) // 2100-01-01T00:00:00Z
        return value >= minimum && value <= maximum
    }

    static func logInvalidTimestamp(
        kind: String,
        propertyID: UUID,
        orgID: UUID,
        value: Date
    ) {
        let formatter = ISO8601DateFormatter()
        print(
            "[RemotePropertyFetch] " +
            "outcome=invalid_timestamp " +
            "field=\(kind) " +
            "propertyID=\(propertyID.uuidString) " +
            "orgID=\(orgID.uuidString) " +
            "value=\(formatter.string(from: value))"
        )
    }
}
