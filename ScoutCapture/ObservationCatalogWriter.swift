import Foundation

/// Local issue-record create and update operations.
protocol ObservationCatalogWriting {
    @discardableResult
    func createObservation(_ observation: Observation) throws -> Observation
    @discardableResult
    func updateObservation(_ observation: Observation) throws -> Observation
    func deleteObservation(id: UUID, propertyID: UUID) throws
}

struct LocalObservationCatalogWriter: ObservationCatalogWriting {
    let store: LocalStore

    @discardableResult
    func createObservation(_ observation: Observation) throws -> Observation {
        try store.createObservation(observation)
    }

    @discardableResult
    func updateObservation(_ observation: Observation) throws -> Observation {
        try store.updateObservation(observation)
    }

    func deleteObservation(id: UUID, propertyID: UUID) throws {
        try store.deleteObservation(id: id, propertyID: propertyID)
    }
}
