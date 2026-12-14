import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointPolicyTests: XCTestCase {
    private let propertyID = UUID()
    private let sessionID = UUID()

    private func shot(id: UUID, bucket: String?, path: String?, checksum: String?, state: String) -> ShotMetadata {
        ShotMetadata(
            shotID: id, propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSinceReferenceDate: 100),
            updatedAt: Date(timeIntervalSinceReferenceDate: 100),
            building: "B1", elevation: "N", detailType: "Overview", angleIndex: 1,
            shotKey: "B1|N|Overview|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: nil, storageBucket: bucket, storagePath: path,
            checksumSHA256: checksum, uploadState: state,
            stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func metadata(shots: [ShotMetadata], guidedShots: [GuidedShot]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: sessionID,
            propertyNameAtCapture: "Test property", propertyNameAtExport: nil,
            startedAt: Date(timeIntervalSinceReferenceDate: 100), endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "test", deviceModel: "test", osVersion: "test",
            shots: shots, issues: [], guidedShots: guidedShots
        )
    }

    func testVerifiedCloudPhotoAndItsGuidedCaptureRemainInCheckpoint() {
        let shotID = UUID()
        let uploaded = shot(
            id: shotID, bucket: "test-media", path: "sessions/\(sessionID.uuidString.lowercased())/shots/photo.jpg",
            checksum: String(repeating: "a", count: 64), state: "uploaded"
        )
        let guided = GuidedShot(title: "Angle 1", shot: Shot(id: shotID), isCompleted: true)
        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            metadata(shots: [uploaded], guidedShots: [guided]), expectedBucket: "test-media"
        )
        XCTAssertEqual(result.shots.map(\.shotID), [shotID])
        XCTAssertEqual(result.guidedShots.first?.shot?.id, shotID)
        XCTAssertEqual(result.guidedShots.first?.isCompleted, true)
    }

    func testPreviousVisitReferenceIsNotCountedAsCurrentDraftPhoto() {
        let currentID = UUID()
        let oldID = UUID()
        let current = shot(
            id: currentID, bucket: "test-media",
            path: "sessions/\(sessionID.uuidString.lowercased())/shots/current.jpg",
            checksum: String(repeating: "a", count: 64), state: "uploaded"
        )
        let old = shot(
            id: oldID, bucket: "test-media",
            path: "sessions/\(UUID().uuidString.lowercased())/shots/old.jpg",
            checksum: String(repeating: "b", count: 64), state: "uploaded"
        )
        let rows = [current, old].map {
            GuidedShot(title: "Angle", shot: Shot(id: $0.shotID), isCompleted: true)
        }
        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            metadata(shots: [current, old], guidedShots: rows), expectedBucket: "test-media"
        )
        XCTAssertEqual(result.shots.map(\.shotID), [currentID])
        XCTAssertEqual(result.guidedShots.first?.shot?.id, currentID)
        XCTAssertNil(result.guidedShots.last?.shot)
    }

    func testDraftMoveMayReplaceOnlyUploadedPriorVisitReferences() {
        let current = shot(
            id: UUID(), bucket: "test-media",
            path: "sessions/\(sessionID.uuidString.lowercased())/shots/current.jpg",
            checksum: String(repeating: "a", count: 64), state: "uploaded"
        )
        let old = shot(
            id: UUID(), bucket: "test-media",
            path: "sessions/\(UUID().uuidString.lowercased())/shots/old.jpg",
            checksum: String(repeating: "b", count: 64), state: "uploaded"
        )
        let currentGuided = GuidedShot(title: "Current", shot: Shot(id: current.shotID), isCompleted: true)
        let oldGuided = GuidedShot(title: "Earlier visit", shot: Shot(id: old.shotID), isCompleted: true)
        let cloud = metadata(shots: [current], guidedShots: [currentGuided])
        XCTAssertTrue(DraftCheckpointPolicy.canReplaceLocalDraftForMove(
            local: metadata(shots: [current, old], guidedShots: [currentGuided, oldGuided]),
            snapshot: cloud, expectedBucket: "test-media"
        ))
        let unsent = shot(id: UUID(), bucket: nil, path: nil, checksum: nil, state: "pending")
        XCTAssertFalse(DraftCheckpointPolicy.canReplaceLocalDraftForMove(
            local: metadata(shots: [current, unsent], guidedShots: [currentGuided]),
            snapshot: cloud, expectedBucket: "test-media"
        ))
    }

    func testLocalOrUnverifiedPhotosReturnGuidedTasksToPending() {
        let localID = UUID()
        let wrongBucketID = UUID()
        let incompleteID = UUID()
        let shots = [
            shot(id: localID, bucket: nil, path: nil, checksum: nil, state: "pending"),
            shot(id: wrongBucketID, bucket: "other", path: "photo.jpg", checksum: String(repeating: "b", count: 64), state: "uploaded"),
            shot(id: incompleteID, bucket: "test-media", path: " ", checksum: "short", state: "uploaded")
        ]
        let guided = shots.map { GuidedShot(title: "Angle", shot: Shot(id: $0.shotID), isCompleted: true) }
        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            metadata(shots: shots, guidedShots: guided), expectedBucket: "test-media"
        )
        XCTAssertTrue(result.shots.isEmpty)
        XCTAssertTrue(result.guidedShots.allSatisfy { $0.shot == nil && !$0.isCompleted })
    }

    func testFingerprintIncludesRawSessionChecksumAndNotesExactly() {
        let identityHash: (Data) -> String = { String(decoding: $0, as: UTF8.self) }
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "note one", sha256Hex: identityHash
        ), "abc123|note one")
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: nil, sha256Hex: identityHash
        ), "abc123|")
        XCTAssertEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "", sha256Hex: identityHash
        ), "abc123|")
        XCTAssertNotEqual(DraftCheckpointPolicy.fingerprint(
            rawSessionJSONSHA256: "abc123", notes: "note two", sha256Hex: identityHash
        ), "abc123|note one")
    }

    func testRetryScheduleStopsAfterFourthFailureOrWhenOffline() {
        XCTAssertEqual((1...4).compactMap {
            DraftCheckpointPolicy.retryDelay(afterFailureCount: $0, isNetworkAvailable: true)
        }, [15, 30, 45, 60])
        XCTAssertNil(DraftCheckpointPolicy.retryDelay(afterFailureCount: 5, isNetworkAvailable: true))
        XCTAssertNil(DraftCheckpointPolicy.retryDelay(afterFailureCount: 1, isNetworkAvailable: false))
    }
}
