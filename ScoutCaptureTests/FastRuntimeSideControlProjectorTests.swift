import Foundation
import XCTest
@testable import ScoutCapture

final class FastRuntimeSideControlProjectorTests: XCTestCase {
    func testCurrentGuidedRowsSortAndRetiredReferenceCarriesForward() {
        let retiredID = UUID()
        let priorRetired = GuidedShot(
            id: retiredID, status: .retired, title: "Old",
            referenceImageLocalIdentifier: "photo-id", referenceImagePath: "/saved/reference.jpg",
            isRetired: true
        )
        let currentRetired = GuidedShot(id: retiredID, status: .retired, title: "Retired", isRetired: true)
        let result = FastRuntimeSideControlProjector.projectCurrentRows(
            observations: [],
            guidedRows: [GuidedShot(title: "Zulu"), currentRetired, GuidedShot(title: "Alpha")],
            otherDraftShotIDs: [],
            priorPayload: FastRuntimeSideControlPayload(
                resolutionRequiredObservations: [], activeObservations: [],
                guidedShots: [], retiredGuidedShots: [priorRetired]
            ),
            currentSessionID: UUID(), includeGuided: true
        )
        XCTAssertEqual(result.guidedShots.map(\.title), ["Alpha", "Zulu"])
        XCTAssertEqual(result.retiredGuidedShots.map(\.id), [retiredID])
        XCTAssertEqual(result.retiredGuidedShots.first?.referenceImagePath, "/saved/reference.jpg")
        XCTAssertEqual(result.retiredGuidedShots.first?.referenceImageLocalIdentifier, "photo-id")
    }

    func testPunchlistExcludesGuidedRows() {
        let result = FastRuntimeSideControlProjector.projectCurrentRows(
            observations: [], guidedRows: [GuidedShot(title: "Overview")],
            otherDraftShotIDs: [], priorPayload: .empty,
            currentSessionID: UUID(), includeGuided: false
        )
        XCTAssertTrue(result.guidedShots.isEmpty)
        XCTAssertTrue(result.retiredGuidedShots.isEmpty)
    }
}
