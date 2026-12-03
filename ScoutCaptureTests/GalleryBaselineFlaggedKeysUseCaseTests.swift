import XCTest
@testable import ScoutCapture

final class GalleryBaselineFlaggedKeysUseCaseTests: XCTestCase {
    func testOnlyBaselineIssueKeysAreReturnedWithStoredElevationIdentity() {
        let propertyID = UUID()
        let baselineID = UUID()
        let otherID = UUID()
        let reader = BaselineIssueReader(observations: [
            Observation(propertyID: propertyID, sessionID: baselineID,
                        building: " B1 ", targetElevation: "N", detailType: " Overview "),
            Observation(propertyID: propertyID, sessionID: baselineID,
                        building: "b1", targetElevation: "North", detailType: "overview"),
            Observation(propertyID: propertyID, sessionID: otherID,
                        building: "B2", targetElevation: "South", detailType: "Sidewalk"),
            Observation(propertyID: propertyID, sessionID: baselineID,
                        building: nil, targetElevation: "North", detailType: "Overview")
        ])

        let keys = GalleryBaselineFlaggedKeysUseCase(reader: reader).keys(
            propertyID: propertyID, baselineSessionID: baselineID
        )

        XCTAssertEqual(keys, ["b1|n|overview|1", "b1|north|overview|1"])
        XCTAssertEqual(reader.readPropertyIDs, [propertyID])
    }

    func testMissingBaselineSkipsObservationRead() {
        let reader = BaselineIssueReader(observations: [])
        XCTAssertTrue(GalleryBaselineFlaggedKeysUseCase(reader: reader).keys(
            propertyID: UUID(), baselineSessionID: nil
        ).isEmpty)
        XCTAssertTrue(reader.readPropertyIDs.isEmpty)
    }
}

private final class BaselineIssueReader: CapturedIssueObservationReading {
    let observations: [Observation]
    var readPropertyIDs: [UUID] = []

    init(observations: [Observation]) {
        self.observations = observations
    }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        readPropertyIDs.append(propertyID)
        return observations
    }
}
