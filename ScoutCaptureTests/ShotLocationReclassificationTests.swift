import XCTest
@testable import ScoutCapture

final class ShotLocationReclassificationTests: XCTestCase {
    private func shot() -> ShotMetadata {
        let propertyID = UUID()
        let sessionID = UUID()
        return ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testGuidedReclassificationUpdatesLocationAndPreservesOtherFields() {
        var metadata = shot()
        let originalID = metadata.shotID
        let date = Date(timeIntervalSince1970: 200)
        ShotLocationReclassification.apply(
            to: &metadata, building: "B2", elevation: "south elevation",
            detailType: "Sidewalk", angleIndex: 0, isGuided: true,
            issueID: nil, issueStatus: nil, captureKind: nil, now: date
        )

        XCTAssertEqual(metadata.shotID, originalID)
        XCTAssertEqual(metadata.building, "B2")
        XCTAssertEqual(metadata.elevation, "South")
        XCTAssertEqual(metadata.detailType, "Sidewalk")
        XCTAssertEqual(metadata.angleIndex, 1)
        XCTAssertEqual(metadata.shotKey, ShotMetadata.makeShotKey(
            building: "B2", elevation: "South", detailType: "Sidewalk", angleIndex: 1
        ))
        XCTAssertEqual(metadata.updatedAt, date)
        XCTAssertTrue(metadata.isGuided)
        XCTAssertFalse(metadata.isFlagged)
        XCTAssertEqual(metadata.originalRelativePath, "Originals/photo.jpg")
    }

    func testFlaggedRetakeRetainsFirstCaptureProvenance() {
        var metadata = shot()
        let issueID = UUID()
        ShotLocationReclassification.apply(
            to: &metadata, building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 2, isGuided: false,
            issueID: issueID, issueStatus: "active", captureKind: "retake"
        )

        XCTAssertFalse(metadata.isGuided)
        XCTAssertTrue(metadata.isFlagged)
        XCTAssertEqual(metadata.issueID, issueID)
        XCTAssertEqual(metadata.issueStatus, "active")
        XCTAssertEqual(metadata.captureKind, "retake")
        XCTAssertEqual(metadata.firstCaptureKind, "captured")
        XCTAssertEqual(metadata.angleIndex, 2)
    }
}
