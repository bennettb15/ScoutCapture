import Foundation

enum RemotePropertyFetchError: LocalizedError {
    case missingRepository
    case missingActiveOrganization
    case timedOut
    case missingPropertyCount
    case inconsistentEmptyResponse(visibleCount: Int)
    case emptyResponseRejected(localCacheCount: Int)
    case orgScopeMismatch(expected: UUID, actual: UUID, propertyID: UUID)
    case duplicatePropertyID(UUID)
    case invalidPropertyName(UUID)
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
        case .missingPropertyCount:
            return "Property count was unavailable for an empty list response."
        case let .inconsistentEmptyResponse(visibleCount):
            return "Property list was empty while the server reported \(visibleCount) visible properties."
        case let .emptyResponseRejected(localCacheCount):
            return "Rejected empty remote property response because local cache contains \(localCacheCount) records."
        case let .orgScopeMismatch(expected, actual, propertyID):
            return "Rejected remote property \(propertyID.uuidString) because org scope \(actual.uuidString) did not match active org \(expected.uuidString)."
        case let .duplicatePropertyID(propertyID):
            return "Rejected remote property response because duplicate property ID \(propertyID.uuidString) was detected."
        case let .invalidPropertyName(propertyID):
            return "Rejected remote property \(propertyID.uuidString) because name was empty."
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
        let validated = try validate(
            records: records,
            localCacheCount: localCacheCount,
            activeOrganizationID: organizationID,
            propertyScoped: propertyScoped
        )
        if validated.isEmpty && localCacheCount == 0 {
            let visibleCount = try await repository.countVisibleProperties(organizationID: organizationID)
            print("[PropertyListEmptyVerification] visibleCount=\(visibleCount)")
            guard visibleCount == 0 else {
                throw RemotePropertyFetchError.inconsistentEmptyResponse(visibleCount: visibleCount)
            }

            // An initial empty list and count can both precede the signed-in
            // organization's populated response. Confirm the list once more
            // before publishing a real empty state to Session View.
            let confirmation = try validate(
                records: try await fetch(organizationID: organizationID),
                localCacheCount: localCacheCount,
                activeOrganizationID: organizationID,
                propertyScoped: propertyScoped
            )
            print("[PropertyListEmptyVerification] confirmationCount=\(confirmation.count)")
            return confirmation
        }
        return validated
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
            guard !trimmedName.isEmpty else {
                throw RemotePropertyFetchError.invalidPropertyName(record.id)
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
