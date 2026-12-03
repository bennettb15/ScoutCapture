import XCTest
@testable import ScoutCapture

final class OriginalPhotoPathCandidatesTests: XCTestCase {
    private func shot(relativePath: String, filename: String) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: UUID(), sessionID: UUID(),
            createdAt: Date(), updatedAt: Date(),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: filename, originalRelativePath: relativePath,
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testPrefersRecordedRelativePathThenFilename() {
        let candidates = OriginalPhotoPathCandidates()
        XCTAssertEqual(candidates.relativePaths(for: shot(
            relativePath: "  Originals/recorded.jpg  ", filename: "other.jpg"
        )), ["Originals/recorded.jpg"])
        XCTAssertEqual(candidates.relativePaths(for: shot(
            relativePath: "  ", filename: " photo.jpg "
        )), ["Originals/photo.jpg"])
    }

    func testMissingFilenameOffersCurrentAndLegacyFormats() {
        let photo = shot(relativePath: "", filename: "")
        XCTAssertEqual(OriginalPhotoPathCandidates().relativePaths(for: photo), [
            "Originals/\(OriginalPhotoFormat.defaultFilename(for: photo.shotID))",
            "Originals/\(OriginalPhotoFormat.legacyHEICFilename(for: photo.shotID))"
        ])
    }
}
