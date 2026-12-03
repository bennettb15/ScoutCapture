import XCTest
@testable import ScoutCapture

final class GuidedReferenceMatchPolicyTests: XCTestCase {
    private func shot(shotKey: String, angle: Int, isGuided: Bool = true) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: UUID(), sessionID: UUID(),
            createdAt: Date(), updatedAt: Date(),
            building: " B1 ", elevation: "North", detailType: " Overview ",
            angleIndex: angle, shotKey: shotKey,
            isGuided: isGuided, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testShotMatchesKeyOrNormalizedFieldsButNotOtherWork() {
        let policy = GuidedReferenceMatchPolicy()
        let row = GuidedShot(
            title: "B1 N Overview", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1
        )
        let key = policy.key(for: row)
        XCTAssertTrue(policy.matches(shot(shotKey: key.uppercased(), angle: 1), guidedShot: row, guidedKey: key))
        XCTAssertTrue(policy.matches(shot(shotKey: "old-key", angle: 1), guidedShot: row, guidedKey: key))
        XCTAssertFalse(policy.matches(shot(shotKey: "old-key", angle: 2), guidedShot: row, guidedKey: key))
        XCTAssertFalse(policy.matches(shot(shotKey: key, angle: 1, isGuided: false), guidedShot: row, guidedKey: key))
    }

    func testSnapshotMatchesIdentityOrNormalizedClassification() {
        let policy = GuidedReferenceMatchPolicy()
        let row = GuidedShot(
            title: "B1 N Overview", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1
        )
        let sameID = GuidedShot(
            id: row.id, title: "old", building: "B2", targetElevation: "South",
            detailType: "Other", angleIndex: 3
        )
        let sameClassification = GuidedShot(
            title: "same", building: " B1 ", targetElevation: "North",
            detailType: " Overview ", angleIndex: 1
        )
        let otherAngle = GuidedShot(
            title: "other", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 2
        )
        let key = policy.key(for: row)
        XCTAssertTrue(policy.matches(sameID, guidedShot: row, guidedKey: key))
        XCTAssertTrue(policy.matches(sameClassification, guidedShot: row, guidedKey: key))
        XCTAssertFalse(policy.matches(otherAngle, guidedShot: row, guidedKey: key))
    }
}
