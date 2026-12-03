import XCTest
@testable import ScoutCapture

final class GuidedShotLabelEditPolicyTests: XCTestCase {
    func testLabelEditUpdatesTitleDetailAndAuditFields() {
        let sessionID = UUID()
        let date = Date(timeIntervalSince1970: 100)
        let original = GuidedShot(
            title: "B1 N Overview", building: " B1 ",
            targetElevation: "North Elevation", detailType: "Overview"
        )

        let updated = GuidedShotLabelEditPolicy.update(
            original, detailLabel: " South Sidewalk ", sessionID: sessionID, now: date
        )

        XCTAssertEqual(updated?.id, original.id)
        XCTAssertEqual(updated?.detailType, "South Sidewalk")
        XCTAssertEqual(updated?.title, "B1 N South Sidewalk")
        XCTAssertEqual(updated?.labelEditedAt, date)
        XCTAssertEqual(updated?.labelEditedInSessionID, sessionID)
    }

    func testBlankLabelIsIgnored() {
        let original = GuidedShot(title: "Original")
        XCTAssertNil(GuidedShotLabelEditPolicy.update(
            original, detailLabel: " \n ", sessionID: UUID()
        ))
    }

    func testSharedContextLabelKeepsExistingShortElevationRules() {
        XCTAssertEqual(CaptureContextLabel.concise(
            building: " B2 ", elevation: "South Elevation", detailType: " Sidewalk "
        ), "B2 S Sidewalk")
        XCTAssertEqual(CaptureContextLabel.shortElevation("Interior"), "Interior")
        XCTAssertEqual(CaptureContextLabel.concise(
            building: nil, elevation: nil, detailType: "Overview"
        ), "Overview")
    }
}
