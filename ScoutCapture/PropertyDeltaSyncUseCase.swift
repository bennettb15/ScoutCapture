import Foundation

struct PropertyDeltaSyncResult {
    let properties: [Property]
    let organizations: [Organization]
    let applied: Int
    let skipped: Int
    let didMutate: Bool
}

struct PropertyDeltaSyncUseCase {
    let planner: any PropertyDeltaPlanning
    let repository: any PropertyDeltaLocalRepository

    func apply(
        records: [RemotePropertyDeltaRecord],
        organizationID: UUID,
        currentProperties: [Property],
        currentOrganizations: [Organization]
    ) -> PropertyDeltaSyncResult {
        var properties = currentProperties
        var organizations = currentOrganizations
        var applied = 0
        var skipped = 0
        var didMutate = false

        for record in records where record.orgID == organizationID {
            let existingIndex = properties.firstIndex(where: { $0.id == record.id })
            let existingProperty = existingIndex.flatMap { properties[$0] }
            let candidate: Property
            switch planner.plan(record: record, existing: existingProperty) {
            case let .correctOrganization(corrected):
                guard let existingIndex, let existingProperty else {
                    skipped += 1
                    continue
                }
                properties[existingIndex] = corrected
                applied += 1
                didMutate = true
                print(
                    "[SyncApply] action=property_org_corrected " +
                    "propertyID=\(record.id.uuidString) " +
                    "staleOrgID=\(existingProperty.orgId?.uuidString ?? "nil") " +
                    "canonicalOrgID=\(record.orgID.uuidString)"
                )
                continue
            case let .skip(localNewer):
                skipped += 1
                if localNewer {
                    print(
                        "[SyncApply] conflictsDetected=1 " +
                        "reason=local_property_newer " +
                        "propertyID=\(record.id.uuidString) " +
                        "orgID=\(organizationID.uuidString)"
                    )
                }
                continue
            case let .upsert(projected):
                candidate = projected
            }

            do {
                let persisted: Property
                if existingProperty != nil {
                    persisted = try repository.update(candidate)
                } else {
                    persisted = try repository.create(candidate)
                }

                var canonical = persisted
                canonical.orgId = candidate.orgId
                canonical.folderId = candidate.folderId
                canonical.captureProfile = candidate.captureProfile
                canonical.clientName = candidate.clientName
                canonical.clientPhone = candidate.clientPhone
                canonical.clientEmail = candidate.clientEmail
                canonical.name = candidate.name
                canonical.address = candidate.address
                canonical.street = candidate.street
                canonical.city = candidate.city
                canonical.state = candidate.state
                canonical.zip = candidate.zip
                canonical.baselineSessionID = candidate.baselineSessionID
                canonical.isArchived = candidate.isArchived
                canonical.deletedAt = candidate.deletedAt
                canonical.createdAt = candidate.createdAt
                canonical.updatedAt = candidate.updatedAt

                if let existingIndex {
                    properties[existingIndex] = canonical
                } else {
                    properties.append(canonical)
                }

                applied += 1
                didMutate = true
            } catch PropertyDeltaLocalRepositoryError.propertyNotFound {
                do {
                    let persisted = try repository.create(candidate)
                    var canonical = persisted
                    canonical.captureProfile = candidate.captureProfile
                    canonical.createdAt = candidate.createdAt
                    canonical.deletedAt = candidate.deletedAt
                    canonical.updatedAt = candidate.updatedAt
                    properties.append(canonical)
                    applied += 1
                    didMutate = true
                } catch {
                    skipped += 1
                    print(
                        "[SyncApply] action=property_upsert_failed " +
                        "propertyID=\(record.id.uuidString) " +
                        "orgID=\(organizationID.uuidString) " +
                        "reason=\(error.localizedDescription)"
                    )
                }
            } catch {
                skipped += 1
                print(
                    "[SyncApply] action=property_upsert_failed " +
                    "propertyID=\(record.id.uuidString) " +
                    "orgID=\(organizationID.uuidString) " +
                    "reason=\(error.localizedDescription)"
                )
            }
        }

        guard didMutate else {
            return PropertyDeltaSyncResult(
                properties: properties, organizations: organizations,
                applied: applied, skipped: skipped, didMutate: false
            )
        }

        properties.sort(by: Self.propertyIsOrderedBefore)
        organizations = (try? repository.organizations()) ?? organizations

        // The LocalStore adapter rewrites updatedAt to "now"; repair the
        // persisted property list once per batch so future delta comparisons remain deterministic.
        do {
            try repository.replaceCache(properties: properties, organizations: organizations)
        } catch {
            print(
                "[SyncApply] action=property_batch_repair_failed " +
                "orgID=\(organizationID.uuidString) " +
                "reason=\(error.localizedDescription)"
            )
        }

        return PropertyDeltaSyncResult(
            properties: properties, organizations: organizations,
            applied: applied, skipped: skipped, didMutate: true
        )
    }

    private static func propertyIsOrderedBefore(_ lhs: Property, _ rhs: Property) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
        return lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
    }
}
