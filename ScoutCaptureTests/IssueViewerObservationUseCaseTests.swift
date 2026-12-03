import XCTest
@testable import ScoutCapture

final class IssueViewerObservationUseCaseTests: XCTestCase {
    func testFindsRequestedIssueThroughPropertyScopedReader() {
        let propertyID = UUID()
        let other = Observation(propertyID: propertyID, statement: "Other")
        let target = Observation(propertyID: propertyID, statement: "Target")
        let reader = Reader(observations: [other, target])
        let useCase = IssueViewerObservationUseCase(reader: reader)

        XCTAssertEqual(useCase.find(propertyID: propertyID, issueID: target.id)?.id, target.id)
        XCTAssertNil(useCase.find(propertyID: propertyID, issueID: UUID()))
        XCTAssertEqual(reader.requestedPropertyIDs, [propertyID, propertyID])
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
