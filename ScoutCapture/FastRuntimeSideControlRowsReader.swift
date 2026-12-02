import Foundation

struct FastRuntimeSideControlRows {
    let observations: [Observation]
    let guidedShots: [GuidedShot]

    static let empty = FastRuntimeSideControlRows(observations: [], guidedShots: [])
}

/// Reads current Active Issues and Guided rows together for the camera side controls.
protocol FastRuntimeSideControlRowsReading: Sendable {
    func fetchCurrentRows(propertyID: UUID, includeGuided: Bool) -> FastRuntimeSideControlRows
}

struct LocalFastRuntimeSideControlRowsReader: FastRuntimeSideControlRowsReading, @unchecked Sendable {
    let store: LocalStore

    func fetchCurrentRows(propertyID: UUID, includeGuided: Bool) -> FastRuntimeSideControlRows {
        (try? store.performFileIOSync {
            FastRuntimeSideControlRows(
                observations: (try? store.fetchObservations(propertyID: propertyID)) ?? [],
                guidedShots: includeGuided
                    ? ((try? store.fetchGuidedShotsForFastCapture(propertyID: propertyID)) ?? [])
                    : []
            )
        }) ?? .empty
    }
}
