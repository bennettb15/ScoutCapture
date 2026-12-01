import Foundation

enum PropertyFreshnessStatus: String, CaseIterable, Equatable {
    case checkingCloudStatus = "checking_cloud_status"
    case current
    case usingLocalCache = "using_local_cache"
    case remoteUpdatesAvailable = "remote_updates_available"
    case needsReview = "needs_review"
    case offline
    case unknown
}

struct PropertyFreshnessUseCase {
    let repository: any PropertySupportReadRepository

    func fetchRemote(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyFreshnessRecord? {
        try await withThrowingTaskGroup(of: RemotePropertyFreshnessRecord?.self) { group in
            group.addTask {
                try await repository.freshness(propertyID: propertyID, organizationID: organizationID)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: 3_000_000_000)
                throw RemotePropertyFetchError.timedOut
            }
            guard let result = try await group.next() else {
                throw RemotePropertyFetchError.timedOut
            }
            group.cancelAll()
            return result
        }
    }

    func fetchDelta(propertyID: UUID, organizationID: UUID) async throws -> RemotePropertyDeltaRecord? {
        try await withThrowingTaskGroup(of: RemotePropertyDeltaRecord?.self) { group in
            group.addTask {
                try await repository.delta(propertyID: propertyID, organizationID: organizationID)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: 3_000_000_000)
                throw RemotePropertyFetchError.timedOut
            }
            guard let result = try await group.next() else {
                throw RemotePropertyFetchError.timedOut
            }
            group.cancelAll()
            return result
        }
    }

    static func evaluate(
        localPropertyID: UUID,
        localOrgID: UUID?,
        localUpdatedAt: Date?,
        localIsArchived: Bool,
        activeOrganizationID: UUID?,
        remote: RemotePropertyFreshnessRecord?,
        hasUnsyncedLocalPropertyWork: Bool
    ) -> (status: PropertyFreshnessStatus, reason: String) {
        guard let remote else {
            return (.needsReview, "remote_property_missing")
        }
        guard remote.id == localPropertyID else {
            return (.needsReview, "remote_property_id_mismatch")
        }
        if let activeOrganizationID, remote.orgID != activeOrganizationID {
            return (.needsReview, "remote_org_mismatch")
        }
        if let localOrgID, remote.orgID != localOrgID {
            return (.needsReview, "local_org_mismatch")
        }
        if remote.deletedAt != nil {
            return (.needsReview, "remote_deleted")
        }
        if remote.isArchived != localIsArchived {
            return (.needsReview, "remote_archived_conflict")
        }
        guard let localUpdatedAt else {
            return hasUnsyncedLocalPropertyWork
                ? (.needsReview, "local_updated_at_missing_with_unsynced_work")
                : (.remoteUpdatesAvailable, "local_updated_at_missing")
        }
        if remote.updatedAt.timeIntervalSince(localUpdatedAt) > 0.001 {
            if hasUnsyncedLocalPropertyWork {
                return (.needsReview, "remote_newer_with_unsynced_local_property_work")
            }
            return (.remoteUpdatesAvailable, "remote_updated_at_newer")
        }
        return (.current, "remote_not_newer")
    }
}
