import Foundation
import XCTest
@testable import ScoutCapture

final class FastRuntimeCaptureMetadataNormalizationTests: XCTestCase {
    func testMissingContextUsesLocationAndPositionFallbacks() {
        let normalized = FastRuntimeCaptureMetadata.normalizedContext(
            nil, fallbackLocationMode: "Interior", fallbackPosition: 3
        )
        XCTAssertEqual(normalized.locationMode, "Interior")
        XCTAssertEqual(normalized.elevation, "Interior")
        XCTAssertEqual(normalized.angleIndex, 3)
        XCTAssertEqual(normalized.building, "B1")
    }

    func testExistingCaptureIdentitySurvivesNormalization() {
        let issueID = UUID(), supersedesID = UUID()
        let source = FastRuntimeCaptureMetadata(
            captureProfile: "commercial", locationMode: "Exterior", building: "B2",
            elevation: "South", detailType: "Sidewalk", trade: "Masonry",
            detailNote: "Crack", priority: "Medium", angleIndex: 2,
            isGuided: false, isFlagged: true, issueID: issueID,
            issueStatus: "active", captureIntentSource: "issue_retake",
            supersedesShotID: supersedesID
        )
        let normalized = FastRuntimeCaptureMetadata.normalizedContext(
            source, fallbackLocationMode: "Interior", fallbackPosition: 1
        )
        XCTAssertEqual(normalized.building, "B2")
        XCTAssertEqual(normalized.elevation, "South")
        XCTAssertEqual(normalized.detailType, "Sidewalk")
        XCTAssertEqual(normalized.angleIndex, 2)
        XCTAssertEqual(normalized.issueID, issueID)
        XCTAssertEqual(normalized.supersedesShotID, supersedesID)
        XCTAssertEqual(normalized.captureIntentSource, "issue_retake")
    }

    func testDraftResumeUsesSelectedProfileWithoutChangingPhotoLabel() {
        let lastPhoto = FastRuntimeCaptureMetadata(
            captureProfile: "commercial", locationMode: "Exterior",
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 4
        )
        let resumed = lastPhoto.withCaptureProfile(.residential)
        XCTAssertEqual(resumed.captureProfile, "residential")
        XCTAssertEqual(resumed.building, lastPhoto.building)
        XCTAssertEqual(resumed.elevation, lastPhoto.elevation)
        XCTAssertEqual(resumed.detailType, lastPhoto.detailType)
        XCTAssertEqual(resumed.angleIndex, lastPhoto.angleIndex)
        XCTAssertEqual(lastPhoto.captureProfile, "commercial")
    }
}
