import Foundation

enum PropertyDeltaDecision {
    case skip(localNewer: Bool)
    case correctOrganization(Property)
    case upsert(Property)
}

protocol PropertyDeltaPlanning {
    func plan(record: RemotePropertyDeltaRecord, existing: Property?) -> PropertyDeltaDecision
}

struct PropertyDeltaPlanner: PropertyDeltaPlanning {
    func plan(record: RemotePropertyDeltaRecord, existing: Property?) -> PropertyDeltaDecision {
        if let existing,
           !LocalConflictRules.shouldApplyPropertyLastWriteWins(
            currentUpdatedAt: existing.updatedAt,
            incomingUpdatedAt: record.updatedAt
           ) {
            if existing.orgId != record.orgID, record.deletedAt == nil, !record.isArchived {
                var corrected = existing
                corrected.orgId = record.orgID
                return .correctOrganization(corrected)
            }
            return .skip(localNewer: existing.updatedAt > record.updatedAt)
        }

        var candidate = property(from: record, createdAt: existing?.createdAt ?? record.createdAt)
        if candidate.captureProfile == nil {
            candidate.captureProfile = existing?.captureProfile
        }
        return .upsert(candidate)
    }

    private func property(from record: RemotePropertyDeltaRecord, createdAt: Date) -> Property {
        let trimmedAddressLine1 = normalizedText(record.addressLine1)
        let trimmedCity = normalizedText(record.city)
        let trimmedState = normalizedText(record.state)
        let trimmedPostalCode = normalizedText(record.postalCode)
        let addressParts = [
            trimmedAddressLine1,
            [trimmedCity, trimmedState].compactMap { $0 }.joined(separator: ", "),
            trimmedPostalCode
        ].compactMap { value -> String? in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }

        return Property(
            id: record.id,
            orgId: record.orgID,
            folderId: normalizedText(record.folderID),
            captureProfile: CaptureProfile(storedValue: record.captureProfile),
            clientName: normalizedText(record.clientName),
            clientPhone: normalizedText(record.clientPhone),
            clientEmail: normalizedText(record.clientEmail),
            name: record.name.trimmingCharacters(in: .whitespacesAndNewlines),
            address: addressParts.joined(separator: ", "),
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
    }

    private func normalizedText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
