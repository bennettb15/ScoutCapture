import XCTest
@testable import ScoutCapture

final class GuidedAnglePolicyTests: XCTestCase {
    private func row(
        _ angle: Int?,
        elevation: String = "North",
        detail: String = "Overview",
        retired: Bool = false,
        capturedAt: Date? = nil
    ) -> GuidedShot {
        GuidedShot(
            status: retired ? .retired : .active,
            title: "B1 \(elevation) \(detail)",
            building: "B1",
            targetElevation: elevation,
            detailType: detail,
            angleIndex: angle,
            shot: capturedAt.map { Shot(capturedAt: $0) },
            isRetired: retired
        )
    }

    func testReclassifyingBetweenContextsReleasesAndReusesFirstAngle() {
        let north = row(1)
        let south = row(1, elevation: "South", detail: "Sidewalk")
        let rows = [north, south]

        XCTAssertEqual(GuidedAnglePolicy.nextAvailableAngle(
            in: rows, building: " B1 ", elevation: "north elevation", detailType: " Overview ",
            excludingGuidedShotID: south.id
        ), 2)
        XCTAssertEqual(GuidedAnglePolicy.nextAvailableAngle(
            in: rows, building: "B1", elevation: "South", detailType: "Sidewalk",
            excludingGuidedShotID: south.id
        ), 1)
    }

    func testRetiredRowDoesNotReserveAngleForReclassification() {
        let retired = row(1, retired: true)
        XCTAssertEqual(GuidedAnglePolicy.nextAvailableAngle(
            in: [retired], building: "B1", elevation: "North", detailType: "Overview",
            excludingGuidedShotID: nil
        ), 1)
    }

    func testStableNormalizationKeepsEarlierCaptureAndFillsDuplicateAngle() {
        let earlier = row(1, capturedAt: Date(timeIntervalSince1970: 1))
        let later = row(1, elevation: "north elevation", capturedAt: Date(timeIntervalSince1970: 2))
        let normalized = GuidedAnglePolicy.normalizedWithStableAngles([later, earlier])

        XCTAssertEqual(normalized.first(where: { $0.id == earlier.id })?.angleIndex, 1)
        XCTAssertEqual(normalized.first(where: { $0.id == later.id })?.angleIndex, 2)
    }
}
