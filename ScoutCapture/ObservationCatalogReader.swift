import Foundation

/// Local issue records used by AppState's Active Issues and capture decisions.
protocol ObservationCatalogReading {
    func fetchObservations(propertyID: UUID) throws -> [Observation]
}

struct LocalObservationCatalogReader: ObservationCatalogReading {
    let store: LocalStore

    func fetchObservations(propertyID: UUID) throws -> [Observation] {
        try store.fetchObservations(propertyID: propertyID)
    }
}
