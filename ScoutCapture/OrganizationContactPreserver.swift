import Foundation

protocol OrganizationContactPreserving {
    func merge(
        incoming: [Organization],
        existing: [Organization],
        legacyContacts: (UUID, String) -> [OrganizationContact]
    ) -> [Organization]
}

struct OrganizationContactPreserver: OrganizationContactPreserving {
    func merge(
        incoming: [Organization],
        existing: [Organization],
        legacyContacts: (UUID, String) -> [OrganizationContact]
    ) -> [Organization] {
        let existingContactsByOrganizationID = Dictionary(
            uniqueKeysWithValues: existing.map { ($0.id, $0.contacts) }
        )
        return incoming.map { organization in
            guard organization.contacts.isEmpty else {
                return organization
            }

            if let preservedContacts = existingContactsByOrganizationID[organization.id],
               !preservedContacts.isEmpty {
                return Organization(
                    id: organization.id,
                    name: organization.name,
                    contacts: preservedContacts
                )
            }

            let recoveredContacts = legacyContacts(organization.id, organization.name)
            guard !recoveredContacts.isEmpty else {
                return organization
            }
            return Organization(
                id: organization.id,
                name: organization.name,
                contacts: recoveredContacts
            )
        }
    }
}
