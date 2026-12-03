import XCTest
@testable import ScoutCapture

final class CameraIssueLookupUseCaseTests: XCTestCase {
    func testFindsOnlyRequestedIssueForProperty() throws {
        let propertyID = UUID()
        let target = Observation(propertyID: propertyID, statement: "Target")
        let other = Observation(propertyID: propertyID, statement: "Other")
        let reader = CameraReader(observations: [other, target])
        let useCase = CameraIssueLookupUseCase(reader: reader)

        XCTAssertEqual(try useCase.find(propertyID: propertyID, issueID: target.id)?.id, target.id)
        XCTAssertNil(try useCase.find(propertyID: propertyID, issueID: UUID()))
        XCTAssertEqual(reader.requestedPropertyIDs, [propertyID, propertyID])
    }

    func testReadFailurePropagatesToCaller() {
        let reader = CameraReader(observations: [], shouldFail: true)
        XCTAssertThrowsError(try CameraIssueLookupUseCase(reader: reader).find(
            propertyID: UUID(), issueID: UUID()
        ))
    }
}

private final class CameraReader: CapturedIssueObservationReading {
    enum Failure: Error { case unavailable }

    let observations: [Observation]
    let shouldFail: Bool
    var requestedPropertyIDs: [UUID] = []

    init(observations: [Observation], shouldFail: Bool = false) {
        self.observations = observations
        self.shouldFail = shouldFail
    }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        requestedPropertyIDs.append(propertyID)
        if shouldFail { throw Failure.unavailable }
        return observations
    }
}
