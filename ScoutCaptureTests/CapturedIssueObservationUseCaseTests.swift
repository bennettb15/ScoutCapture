import XCTest
@testable import ScoutCapture

private struct InMemoryCapturedIssueReader: CapturedIssueObservationReading {
    let observations: [Observation]
    var shouldFail = false

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        if shouldFail { throw NSError(domain: "CapturedIssueTest", code: 1) }
        return observations
    }
}

final class CapturedIssueObservationUseCaseTests: XCTestCase {
    func testFindsArmedOrShotLinkedIssue() {
        let propertyID = UUID()
        let shotID = UUID()
        let armed = Observation(propertyID: propertyID)
        let linked = Observation(propertyID: propertyID, linkedShotID: shotID)
        let reader = InMemoryCapturedIssueReader(observations: [armed, linked])
        let useCase = CapturedIssueObservationUseCase(reader: reader)

        XCTAssertEqual(useCase.observation(
            propertyID: propertyID, shotID: shotID, armedObservationID: armed.id
        )?.id, armed.id)
        XCTAssertEqual(useCase.observation(
            propertyID: propertyID, shotID: shotID, armedObservationID: nil
        )?.id, linked.id)
    }

    func testFindsShotInIssuePhotoCollection() {
        let propertyID = UUID()
        let shot = Shot()
        let observation = Observation(propertyID: propertyID, shots: [shot])

        XCTAssertEqual(CapturedIssueObservationUseCase(reader: InMemoryCapturedIssueReader(
            observations: [observation]
        )).observation(propertyID: propertyID, shotID: shot.id, armedObservationID: nil)?.id,
        observation.id)
    }

    func testFailedReadDoesNotInventIssue() {
        let useCase = CapturedIssueObservationUseCase(reader: InMemoryCapturedIssueReader(
            observations: [], shouldFail: true
        ))
        XCTAssertNil(useCase.observation(
            propertyID: UUID(), shotID: UUID(), armedObservationID: UUID()
        ))
    }
}
