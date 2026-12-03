import XCTest
@testable import ScoutCapture

final class FollowUpPhotoCountPolicyTests: XCTestCase {
    private func shot(
        key: String = "b1|north|overview|1",
        guided: Bool = false,
        flagged: Bool = false,
        issueID: UUID? = nil,
        captureKind: String? = nil
    ) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: UUID(), sessionID: UUID(),
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: key,
            isGuided: guided, isFlagged: flagged, issueID: issueID,
            issueStatus: nil, captureKind: captureKind,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testCountsEachRetakePathOnceAndExcludesNewPhotos() {
        let oldIssueID = UUID()
        let explicitRetake = shot(captureKind: "RETAKE")
        let guidedReplacement = shot(guided: true)
        let issueFollowUp = shot(flagged: true, issueID: oldIssueID)
        let guidedFollowUp = shot(key: " B1|NORTH|OVERVIEW|1 ", guided: true)
        let newNormal = shot()
        let newIssue = shot(flagged: true, issueID: UUID())
        let normalWithOldKey = shot(key: "b1|north|overview|1")
        let flaggedWithOldKey = shot(key: "b1|north|overview|1", guided: true, flagged: true)

        let count = FollowUpPhotoCountPolicy.retakenCount(
            shots: [explicitRetake, guidedReplacement, issueFollowUp, guidedFollowUp,
                    newNormal, newIssue, normalWithOldKey, flaggedWithOldKey],
            guidedReplacementShotIDs: [guidedReplacement.shotID],
            priorFlaggedIssueIDs: [oldIssueID],
            priorGuidedShotKeys: ["b1|north|overview|1"]
        )

        XCTAssertEqual(count, 4)
    }
}
