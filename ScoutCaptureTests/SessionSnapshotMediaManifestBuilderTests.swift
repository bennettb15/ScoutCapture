import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotMediaManifestBuilderTests: XCTestCase {
    func testRemoteShotManifestKeepsStorageIdentityAndUsesByteSizeFallback() {
        let shotID = UUID()
        let userID = UUID()
        let shot = ShotMetadata(
            shotID: shotID, propertyID: UUID(), sessionID: UUID(),
            createdAt: Date(timeIntervalSinceReferenceDate: 100),
            updatedAt: Date(timeIntervalSinceReferenceDate: 100),
            capturedByUserID: userID, capturedByEmail: "captured@example.com",
            building: "B1", elevation: "N", detailType: "Overview", angleIndex: 1,
            shotKey: "B1|N|Overview|1", isGuided: false, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: nil, storageBucket: "test-media",
            storagePath: "org/session/photo.jpg",
            checksumSHA256: String(repeating: "a", count: 64), byteSize: 1234,
            uploadState: "uploaded", stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        let item = SessionSnapshotMediaManifestBuilder.remoteItem(for: shot)
        XCTAssertEqual(item.id, shotID)
        XCTAssertEqual(item.originalByteSize, 1234)
        XCTAssertFalse(item.localOriginalExists)
        XCTAssertTrue(item.storageBucketPresent)
        XCTAssertTrue(item.storagePathPresent)
        XCTAssertTrue(item.checksumPresent)
        XCTAssertEqual(item.capturedByUserID, userID)
    }
}
