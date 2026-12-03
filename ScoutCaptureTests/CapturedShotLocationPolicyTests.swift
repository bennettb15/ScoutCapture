import XCTest
@testable import ScoutCapture

final class CapturedShotLocationPolicyTests: XCTestCase {
    private func selected(reservedAngle: Int? = nil) -> CapturedShotLocationPolicy {
        CapturedShotLocationPolicy(
            selectedBuilding: " B1 ", selectedElevation: "North Elevation",
            selectedDetailType: " Overview ", isGuidedHint: false,
            reservedAngleIndex: reservedAngle
        )
    }

    func testGuidedTargetSuppliesLocationAndLocksAngleWhenUnreserved() {
        var location = selected()
        location.applyGuided(GuidedShot(
            title: "South Sidewalk", building: " B2 ",
            targetElevation: "South Elevation", detailType: " Sidewalk ", angleIndex: 3
        ))

        XCTAssertEqual(location.building, "B2")
        XCTAssertEqual(location.elevation, "South")
        XCTAssertEqual(location.detailType, "Sidewalk")
        XCTAssertEqual(location.angleIndex, 3)
        XCTAssertTrue(location.hasLockedAngleIndex)
        XCTAssertTrue(location.isGuided)
    }

    func testReservedAnglePreventsGuidedReplacementButIssueCanMoveLocation() {
        var location = selected(reservedAngle: 2)
        location.applyGuided(GuidedShot(
            title: "South Sidewalk", building: "B2", targetElevation: "South",
            detailType: "Sidewalk", angleIndex: 7
        ))
        location.applyObservation(Observation(
            propertyID: UUID(), building: "B3", targetElevation: "West",
            detailType: " Entry "
        ), persistedIssueAngle: 9)

        XCTAssertEqual(location.building, "B3")
        XCTAssertEqual(location.elevation, "West")
        XCTAssertEqual(location.detailType, "Entry")
        XCTAssertEqual(location.angleIndex, 2)
        XCTAssertFalse(location.isGuided)
    }

    func testRetakeKeepsAngleWhileIssueUpdatesLocation() {
        var location = selected()
        location.applyRetake(
            building: "B4", elevation: "East", detailType: "Overview", angleIndex: 4
        )
        location.applyObservation(Observation(
            propertyID: UUID(), building: "B4", targetElevation: "South",
            detailType: "Sidewalk"
        ), persistedIssueAngle: 1)

        XCTAssertEqual(location.elevation, "South")
        XCTAssertEqual(location.detailType, "Sidewalk")
        XCTAssertEqual(location.angleIndex, 4)
    }

    func testUnreservedIssueUsesPersistedAngle() {
        var location = selected()
        location.applyObservation(Observation(propertyID: UUID()), persistedIssueAngle: 5)
        XCTAssertEqual(location.angleIndex, 5)
        XCTAssertTrue(location.hasLockedAngleIndex)
    }
}
