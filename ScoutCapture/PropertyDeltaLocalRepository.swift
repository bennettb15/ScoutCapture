import Foundation

enum PropertyDeltaLocalRepositoryError: Error {
    case propertyNotFound
}

protocol PropertyDeltaLocalRepository {
    func create(_ property: Property) throws -> Property
    func update(_ property: Property) throws -> Property
    func organizations() throws -> [Organization]
    func replaceCache(properties: [Property], organizations: [Organization]) throws
}

struct LocalStorePropertyDeltaRepository: PropertyDeltaLocalRepository {
    let store: LocalStore

    func create(_ property: Property) throws -> Property {
        try store.createProperty(property)
    }

    func update(_ property: Property) throws -> Property {
        do {
            return try store.updateProperty(property)
        } catch LocalStore.StoreError.propertyNotFound {
            throw PropertyDeltaLocalRepositoryError.propertyNotFound
        }
    }

    func organizations() throws -> [Organization] {
        try store.fetchOrganizations()
    }

    func replaceCache(properties: [Property], organizations: [Organization]) throws {
        try store.replacePropertyListCacheAtomically(
            properties: properties, organizations: organizations
        )
    }
}
