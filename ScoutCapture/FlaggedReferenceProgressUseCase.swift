import Foundation

protocol FlaggedReferenceObservationReading {
    func localObservations(propertyID: UUID) -> [Observation]
}

struct FlaggedReferenceProgressUseCase {
    let reader: any FlaggedReferenceObservationReading

    func load(
        propertyID: UUID,
        currentSessionID: UUID,
        currentSessionStart: Date
    ) -> FlaggedReferenceProgressSnapshot {
        FlaggedReferenceProgressPolicy().snapshot(
            from: reader.localObservations(propertyID: propertyID),
            currentSessionID: currentSessionID,
            currentSessionStart: currentSessionStart
        )
    }
}
