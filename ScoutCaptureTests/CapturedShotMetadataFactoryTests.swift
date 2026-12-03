import XCTest
@testable import ScoutCapture

final class CapturedShotMetadataFactoryTests: XCTestCase {
    private func input(shot: Shot, isFlagged: Bool) -> CapturedShotMetadataInput {
        CapturedShotMetadataInput(
            shot: shot,
            propertyID: UUID(),
            sessionID: UUID(),
            imageByteSize: 123,
            building: "B1",
            elevation: "south elevation",
            detailType: "Sidewalk",
            angleIndex: 2,
            isGuided: !isFlagged,
            isFlagged: isFlagged,
            issueID: isFlagged ? UUID() : nil,
            issueStatus: isFlagged ? "active" : nil,
            captureKind: isFlagged ? "captured" : nil,
            firstCaptureKind: isFlagged ? "captured" : nil,
            note: "test note",
            trade: "Masonry",
            priority: "Medium",
            actorUserID: UUID(),
            actorEmail: " brian@example.com ",
            captureMode: "normal",
            lens: "1x",
            exifOrientation: 1,
            latitude: 1.0,
            longitude: 2.0,
            accuracyMeters: 3.0,
            imageWidth: 100,
            imageHeight: 200
        )
    }

    func testFlaggedCaptureHasCanonicalLocationAndUploadFields() {
        let shot = Shot(
            capturedAt: Date(timeIntervalSince1970: 100),
            imageLocalIdentifier: "/local/DSC 1.heic"
        )
        let input = input(shot: shot, isFlagged: true)
        let metadata = CapturedShotMetadataFactory.make(input)

        XCTAssertEqual(metadata.shotID, shot.id)
        XCTAssertEqual(metadata.elevation, "South")
        XCTAssertEqual(metadata.angleIndex, 2)
        XCTAssertEqual(metadata.shotKey, ShotMetadata.makeShotKey(
            building: "B1", elevation: "South", detailType: "Sidewalk", angleIndex: 2
        ))
        XCTAssertEqual(metadata.originalFilename, "DSC 1.heic")
        XCTAssertEqual(metadata.originalRelativePath, "Originals/DSC 1.heic")
        XCTAssertEqual(metadata.originalByteSize, 123)
        XCTAssertEqual(metadata.byteSize, 123)
        XCTAssertEqual(metadata.uploadState, "pending")
        XCTAssertEqual(metadata.capturedByEmail, "brian@example.com")
        XCTAssertEqual(metadata.uploadedByUserID, input.actorUserID)
        XCTAssertEqual(metadata.priority, "Medium")
        XCTAssertEqual(metadata.trade, "Masonry")
        XCTAssertTrue(metadata.stampedFilename?.hasPrefix("B1_South_Sidewalk_A2_") == true)
        XCTAssertEqual(metadata.stampedRelativePath, "Stamped/\(metadata.stampedFilename ?? "")")
    }

    func testGuidedCaptureOmitsIssueFieldsAndUsesDefaultOriginalName() {
        let shot = Shot(capturedAt: Date(timeIntervalSince1970: 100))
        let metadata = CapturedShotMetadataFactory.make(input(shot: shot, isFlagged: false))

        XCTAssertEqual(metadata.originalFilename, OriginalPhotoFormat.defaultFilename(for: shot.id))
        XCTAssertTrue(metadata.isGuided)
        XCTAssertFalse(metadata.isFlagged)
        XCTAssertNil(metadata.priority)
        XCTAssertNil(metadata.trade)
        XCTAssertNil(metadata.issueID)
    }
}
