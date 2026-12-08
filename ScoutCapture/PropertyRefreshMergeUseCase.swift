import Foundation

protocol PropertyRefreshMerging {
    func mergeProperties(
        organizationID: UUID,
        remoteProperties: [Property],
        localProperties: [Property],
        pendingArchiveStateByPropertyID: [UUID: Bool],
        now: Date,
        archivePreservationInterval: TimeInterval
    ) -> [Property]

    func mergeOrganizations(
        organizationID: UUID,
        remoteOrganizations: [Organization],
        localOrganizations: [Organization]
    ) -> [Organization]
}

struct PropertyRefreshMergeUseCase: PropertyRefreshMerging {
    func mergeProperties(
        organizationID: UUID,
        remoteProperties: [Property],
        localProperties: [Property],
        pendingArchiveStateByPropertyID: [UUID: Bool],
        now: Date,
        archivePreservationInterval: TimeInterval
    ) -> [Property] {
        let localByID = Dictionary(uniqueKeysWithValues: localProperties.map { ($0.id, $0) })
        let adjustedRemoteProperties = remoteProperties.map { remote in
            if let pendingArchiveState = pendingArchiveStateByPropertyID[remote.id] {
                var preserved = remote
                preserved.isArchived = pendingArchiveState
                if let local = localByID[remote.id] {
                    preserved.updatedAt = max(local.updatedAt, remote.updatedAt)
                }
                return preserved
            }

            guard let local = localByID[remote.id],
                  local.orgId == organizationID,
                  local.deletedAt == nil,
                  remote.deletedAt == nil,
                  local.isArchived != remote.isArchived,
                  local.updatedAt > remote.updatedAt,
                  now.timeIntervalSince(local.updatedAt) <= archivePreservationInterval else {
                return remote
            }

            var preserved = remote
            preserved.isArchived = local.isArchived
            preserved.updatedAt = local.updatedAt
            return preserved
        }
        let remoteIDs = Set(adjustedRemoteProperties.map(\.id))
        let preserved = localProperties.filter { property in
            guard !remoteIDs.contains(property.id) else { return false }
            return property.orgId != organizationID || property.deletedAt != nil || property.isArchived
        }
        return (preserved + adjustedRemoteProperties).sorted(by: Self.propertyIsOrderedBefore)
    }

    func mergeOrganizations(
        organizationID: UUID,
        remoteOrganizations: [Organization],
        localOrganizations: [Organization]
    ) -> [Organization] {
        var merged = localOrganizations
        guard let replacement = remoteOrganizations.first(where: { $0.id == organizationID }) else {
            return merged
        }
        if let index = merged.firstIndex(where: { $0.id == organizationID }) {
            merged[index] = replacement
        } else {
            merged.append(replacement)
        }
        return merged
    }

    private static func propertyIsOrderedBefore(_ lhs: Property, _ rhs: Property) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
        return lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
    }
}
