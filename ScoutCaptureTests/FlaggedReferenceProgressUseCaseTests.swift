import XCTest
@testable import ScoutCapture

final class FlaggedReferenceProgressUseCaseTests: XCTestCase {
    func testLoadsRequestedPropertyAndComputesProgress() {
        let propertyID = UUID()
        let sessionID = UUID()
        let observation = Observation(
            propertyID: propertyID,
            createdAt: Date(timeIntervalSince1970: 100),
            status: .active
        )
        let reader = Reader(observations: [observation])

        let result = FlaggedReferenceProgressUseCase(reader: reader).load(
            propertyID: propertyID,
            currentSessionID: sessionID,
            currentSessionStart: Date(timeIntervalSince1970: 200)
        )

        XCTAssertEqual(reader.requestedPropertyIDs, [propertyID])
        XCTAssertEqual(result.referenceIDs, [observation.id])
        XCTAssertEqual(result.pendingCount, 1)
    }
}

private final class Reader: FlaggedReferenceObservationReading {
    let observations: [Observation]
    var requestedPropertyIDs: [UUID] = []

    init(observations: [Observation]) {
        self.observations = observations
    }

    func localObservations(propertyID: UUID) -> [Observation] {
        requestedPropertyIDs.append(propertyID)
        return observations
    }
}
