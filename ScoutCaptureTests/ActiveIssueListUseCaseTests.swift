import XCTest
@testable import ScoutCapture

private struct InMemoryActiveIssueListReader: CapturedIssueObservationReading {
    let propertyID: UUID
    let observations: [Observation]
    let shouldFail: Bool

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        if shouldFail || propertyID != self.propertyID {
            throw NSError(domain: "Test", code: 1)
        }
        return observations
    }
}

final class ActiveIssueListUseCaseTests: XCTestCase {
    func testLoadsOnlyRowsForRequestedPropertyThroughReader() throws {
        let propertyID = UUID()
        let active = Observation(propertyID: propertyID, statement: "Active", status: .active)
        let required = Observation(
            propertyID: propertyID, statement: "Required", status: .resolutionRequired
        )
        let useCase = ActiveIssueListUseCase(reader: InMemoryActiveIssueListReader(
            propertyID: propertyID, observations: [required, active], shouldFail: false
        ))

        let result = try useCase.load(
            propertyID: propertyID, currentSessionID: UUID(), currentSessionStart: Date(),
            portalReconciliationInProgress: false
        )

        XCTAssertEqual(result.active.map(\.id), [active.id])
        XCTAssertEqual(result.resolutionRequired.map(\.id), [required.id])
    }

    func testReadFailurePropagatesToCameraFallback() {
        let useCase = ActiveIssueListUseCase(reader: InMemoryActiveIssueListReader(
            propertyID: UUID(), observations: [], shouldFail: true
        ))
        XCTAssertThrowsError(try useCase.load(
            propertyID: UUID(), currentSessionID: nil, currentSessionStart: nil,
            portalReconciliationInProgress: false
        ))
    }
}
