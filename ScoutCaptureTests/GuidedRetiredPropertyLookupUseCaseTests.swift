import XCTest
@testable import ScoutCapture

final class GuidedRetiredPropertyLookupUseCaseTests: XCTestCase {
    func testReadsPropertyRowsAndReturnsOnlyRestorableRetiredRow() {
        let propertyID = UUID()
        let retired = GuidedShot(status: .retired, title: "Retired", isRetired: true)
        let active = GuidedShot(title: "Active")
        let reader = RetiredLookupReader(rows: [active, retired])

        let result = GuidedRetiredPropertyLookupUseCase(
            guidedReader: reader,
            restore: GuidedRetiredRestoreUseCase(
                observationReader: reader, metadataReader: reader
            )
        ).rows(propertyID: propertyID)

        XCTAssertEqual(result.map(\.id), [retired.id])
        XCTAssertEqual(reader.guidedPropertyIDs, [propertyID])
        XCTAssertEqual(reader.observationPropertyIDs, [propertyID])
    }
}

private final class RetiredLookupReader: GalleryBaselineGuidedReading,
    CapturedIssueObservationReading, FlaggedAngleMetadataReading {
    let rows: [GuidedShot]
    var guidedPropertyIDs: [UUID] = []
    var observationPropertyIDs: [UUID] = []

    init(rows: [GuidedShot]) { self.rows = rows }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        guidedPropertyIDs.append(propertyID)
        return rows
    }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        observationPropertyIDs.append(propertyID)
        return []
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] { [] }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        throw NSError(domain: "No session", code: 1)
    }
}
