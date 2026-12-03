import XCTest
@testable import ScoutCapture

final class GuidedRetiredRestoreUseCaseTests: XCTestCase {
    func testReturnsManuallyRetiredRowThroughPropertyScopedReaders() {
        let propertyID = UUID()
        let retired = GuidedShot(
            status: .retired, title: "B1 N Overview", building: "B1",
            targetElevation: "North", detailType: "Overview", angleIndex: 1,
            isRetired: true, retiredAt: Date(), retiredInSessionID: UUID()
        )
        let active = GuidedShot(title: "B1 N Overview 2")
        let reader = RestoreReader()

        let result = GuidedRetiredRestoreUseCase(
            observationReader: reader, metadataReader: reader
        ).restorableRows(from: [active, retired], propertyID: propertyID)

        XCTAssertEqual(result.map(\.id), [retired.id])
        XCTAssertEqual(reader.observationPropertyIDs, [propertyID])
        XCTAssertEqual(reader.sessionPropertyIDs, [propertyID])
    }

    func testNoRetiredRowsSkipsAllReads() {
        let reader = RestoreReader()
        let result = GuidedRetiredRestoreUseCase(
            observationReader: reader, metadataReader: reader
        ).restorableRows(from: [GuidedShot(title: "Active")], propertyID: UUID())

        XCTAssertTrue(result.isEmpty)
        XCTAssertTrue(reader.observationPropertyIDs.isEmpty)
        XCTAssertTrue(reader.sessionPropertyIDs.isEmpty)
    }
}

private final class RestoreReader: CapturedIssueObservationReading, FlaggedAngleMetadataReading {
    var observationPropertyIDs: [UUID] = []
    var sessionPropertyIDs: [UUID] = []

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        observationPropertyIDs.append(propertyID)
        return []
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] {
        sessionPropertyIDs.append(propertyID)
        return []
    }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        throw NSError(domain: "No session", code: 1)
    }
}
