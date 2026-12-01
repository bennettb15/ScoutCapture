import Foundation

protocol PropertyRefreshChangeDetecting {
    func hasChanges(
        currentProperties: [Property],
        incomingProperties: [Property],
        currentOrganizations: [Organization],
        incomingOrganizations: [Organization],
        currentCaches: HubCachePayload,
        incomingCaches: HubCachePayload
    ) -> Bool
}

struct PropertyRefreshChangeDetector: PropertyRefreshChangeDetecting {
    func hasChanges(
        currentProperties: [Property],
        incomingProperties: [Property],
        currentOrganizations: [Organization],
        incomingOrganizations: [Organization],
        currentCaches: HubCachePayload,
        incomingCaches: HubCachePayload
    ) -> Bool {
        guard propertiesMatch(currentProperties, incomingProperties) else { return true }
        guard currentOrganizations == incomingOrganizations else { return true }
        if incomingCaches.includesSessionDetails {
            if currentCaches.sessionIndex != incomingCaches.sessionIndex { return true }
            if currentCaches.drafts != incomingCaches.drafts { return true }
            if currentCaches.pending != incomingCaches.pending { return true }
        }
        return currentCaches.meta != incomingCaches.meta
    }

    private func propertiesMatch(_ lhs: [Property], _ rhs: [Property]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (left, right) in zip(lhs, rhs) {
            guard propertyMatches(left, right) else { return false }
        }
        return true
    }

    private func propertyMatches(_ lhs: Property, _ rhs: Property) -> Bool {
        lhs.id == rhs.id &&
        lhs.orgId == rhs.orgId &&
        lhs.captureProfile == rhs.captureProfile &&
        lhs.name == rhs.name &&
        lhs.address == rhs.address &&
        lhs.street == rhs.street &&
        lhs.city == rhs.city &&
        lhs.state == rhs.state &&
        lhs.zip == rhs.zip &&
        lhs.clientName == rhs.clientName &&
        lhs.clientEmail == rhs.clientEmail &&
        lhs.clientPhone == rhs.clientPhone &&
        lhs.baselineSessionID == rhs.baselineSessionID &&
        lhs.isArchived == rhs.isArchived &&
        lhs.deletedAt == rhs.deletedAt
    }
}
