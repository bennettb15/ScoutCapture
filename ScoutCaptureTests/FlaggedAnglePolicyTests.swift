import XCTest
@testable import ScoutCapture

final class FlaggedAnglePolicyTests: XCTestCase {
    private func candidate(
        _ angle: Int,
        building: String = "B1",
        elevation: String = "North",
        detailType: String = "Overview"
    ) -> FlaggedAnglePolicy.Candidate {
        .init(
            shotID: UUID(), building: building, elevation: elevation,
            detailType: detailType, angleIndex: angle
        )
    }

    func testReclassificationExcludesTheEditedShotAndUsesFirstGap() {
        let edited = candidate(1)
        let other = candidate(3)
        let result = FlaggedAnglePolicy.nextAvailableAngle(
            among: [edited, other],
            building: " b1 ", elevation: "north elevation", detailType: " overview ",
            excludingShotID: edited.shotID
        )
        XCTAssertEqual(result, 1)
    }

    func testOtherLocationDoesNotReserveAngle() {
        let north = candidate(1)
        let south = candidate(1, elevation: "South", detailType: "Sidewalk")
        let result = FlaggedAnglePolicy.nextAvailableAngle(
            among: [north, south], building: "B1", elevation: "North", detailType: "Overview",
            excludingShotID: nil
        )
        XCTAssertEqual(result, 2)
    }

    func testExistingAnglesAcrossSessionsReserveTheFirstTwoSlots() {
        let result = FlaggedAnglePolicy.nextAvailableAngle(
            among: [candidate(2), candidate(1)],
            building: "B1", elevation: "North", detailType: "Overview",
            excludingShotID: nil
        )
        XCTAssertEqual(result, 3)
    }
}
