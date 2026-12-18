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

    func testNotesTitleFollowsSelectedGuidedShot() {
        let shot = GuidedShot(title: "Overview", building: "B1", targetElevation: "North",
                              detailType: "Overview", angleIndex: 2)
        XCTAssertEqual(PhotoNotesHeading(guided: shot).title, "B1 N Overview - Angle 2")
        XCTAssertEqual(PhotoNotesHeading(guided: GuidedShot(title: "Roof")).title, "Roof - Angle 1")
    }

    func testFlaggedNotesUseTheIssueAngleBeforeTheComputedAngle() {
        var item = Observation(propertyID: UUID(), building: "B1", targetElevation: "North",
                               detailType: "Overview", targetAngleIndex: 3)
        XCTAssertEqual(PhotoNotesHeading(issue: item, displayAngle: 8).title, "B1 N Overview - Angle 3")
        item.targetAngleIndex = nil
        XCTAssertEqual(PhotoNotesHeading(issue: item, displayAngle: 12).title, "B1 N Overview - Angle 12")
        XCTAssertEqual(PhotoNotesHeading(issue: item, displayAngle: nil).angle, 1)
    }
}
