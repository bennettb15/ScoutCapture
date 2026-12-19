import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointPolicyTests: XCTestCase {
    private let propertyID = UUID()
    private let sessionID = UUID()

    private func storagePath(sessionID: UUID, shotID: UUID) -> String {
        "sessions/\(sessionID.uuidString.lowercased())/shots/\(shotID.uuidString.lowercased())/photo.jpg"
    }

    private func shot(id: UUID, bucket: String?, path: String?, checksum: String?, state: String,
                      sourceSessionID: UUID? = nil) -> ShotMetadata {
        ShotMetadata(
            shotID: id, propertyID: propertyID, sessionID: sourceSessionID ?? sessionID,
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
            id: shotID, bucket: "test-media", path: storagePath(sessionID: sessionID, shotID: shotID),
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
            path: storagePath(sessionID: sessionID, shotID: currentID),
            checksum: String(repeating: "a", count: 64), state: "uploaded"
        )
        let oldSessionID = UUID()
        let old = shot(
            id: oldID, bucket: "test-media",
            path: storagePath(sessionID: oldSessionID, shotID: oldID),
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

    func testVerifiedGalleryVisitsStayOutOfGuidedAndDoNotBlockReturn() {
        let visit = UUID(), recovered = UUID(), active = UUID()
        let path = "/Properties/\(propertyID)/Sessions/\(visit)/Originals/\(recovered).jpg"
        let row = GuidedShot(id: recovered, title: "Overview", angleIndex: 6, referenceImagePath: path)
        let current = GuidedShot(id: active, title: "Overview", angleIndex: 6,
                                 shot: Shot(id: active), isCompleted: true)
        let stale = shot(id: recovered, bucket: nil, path: nil, checksum: nil, state: "pending")
        let local = metadata(shots: [stale], guidedShots: [row, current])
        let verified = GalleryOnlyReferences(propertyID: propertyID,
            visits: [recovered.uuidString.lowercased(): visit])
        XCTAssertEqual(verified.operationalRows([row, current]), [current])
        let filtered = verified.draft(local) { _ in false }
        XCTAssertTrue(filtered.shots.isEmpty)
        XCTAssertEqual(filtered.guidedShots, [current])
        XCTAssertEqual(verified.draft(local) { _ in true }.shots.map(\.shotID), [recovered])
        var reused = row
        reused.shot = Shot(id: active)
        XCTAssertEqual(verified.operationalRows([reused]), [reused])
        for receipt in [GalleryOnlyReferences(propertyID: propertyID, visits: [:]),
                        GalleryOnlyReferences(propertyID: UUID(), visits: verified.visits),
                        GalleryOnlyReferences(propertyID: propertyID, visits: [recovered.uuidString.lowercased(): UUID()])] {
            XCTAssertEqual(receipt.draft(local) { _ in false }.shots.map(\.shotID), [recovered])
        }
    }

    func testPriorVisitPhotosStayOutOfCurrentDraftTransferCheckpoint() throws {
        let priorID = UUID()
        let currentID = UUID()
        let priorSessionID = UUID()
        let cloudHash = String(repeating: "a", count: 64)
        let prior = shot(id: priorID, bucket: "test-media",
                         path: storagePath(sessionID: priorSessionID, shotID: priorID),
                         checksum: cloudHash, state: "uploaded", sourceSessionID: priorSessionID)
        let current = shot(id: currentID, bucket: "test-media",
                           path: storagePath(sessionID: sessionID, shotID: currentID),
                           checksum: cloudHash, state: "uploaded")
        let tasks = [priorID, currentID].map {
            GuidedShot(title: "Angle", shot: Shot(id: $0), isCompleted: true)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let persisted = try decoder.decode(
            SessionMetadata.self,
            from: encoder.encode(metadata(shots: [prior, current], guidedShots: tasks))
        )
        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            persisted, expectedBucket: "test-media"
        )
        XCTAssertEqual(result.shots.map(\.shotID), [currentID])
        XCTAssertNil(result.guidedShots.first?.shot)
        XCTAssertEqual(result.guidedShots.first?.isCompleted, false)
        XCTAssertEqual(result.guidedShots.last?.shot?.id, currentID)
    }

    func testCurrentRetakeReplacesOldGuidedLinkInTransferCheckpoint() throws {
        let priorID = UUID()
        let currentID = UUID()
        let priorSessionID = UUID()
        let cloudHash = String(repeating: "a", count: 64)
        let prior = shot(id: priorID, bucket: "test-media",
                         path: storagePath(sessionID: priorSessionID, shotID: priorID),
                         checksum: cloudHash, state: "uploaded", sourceSessionID: priorSessionID)
        var current = shot(id: currentID, bucket: "test-media",
                           path: storagePath(sessionID: sessionID, shotID: currentID),
                           checksum: cloudHash, state: "uploaded")
        current.supersedesShotID = priorID
        let task = GuidedShot(id: priorID, title: "Angle 1",
                              shot: Shot(id: priorID), isCompleted: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let persisted = try decoder.decode(
            SessionMetadata.self,
            from: encoder.encode(metadata(shots: [prior, current], guidedShots: [task]))
        )

        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            persisted, expectedBucket: "test-media"
        )

        XCTAssertEqual(result.shots.map(\.shotID), [currentID])
        XCTAssertEqual(result.guidedShots.map(\.shot?.id), [currentID])
        XCTAssertEqual(result.guidedShots.map(\.isCompleted), [true])
    }

    func testReturningDraftMayReplaceOnlyCloudBackedPriorVisitPhotos() {
        let priorID = UUID()
        let currentID = UUID()
        let priorSessionID = UUID()
        let checksum = String(repeating: "a", count: 64)
        let prior = shot(id: priorID, bucket: "test-media",
                         path: storagePath(sessionID: priorSessionID, shotID: priorID),
                         checksum: checksum, state: "uploaded", sourceSessionID: priorSessionID)
        let current = shot(id: currentID, bucket: "test-media",
                           path: storagePath(sessionID: sessionID, shotID: currentID),
                           checksum: checksum, state: "uploaded")
        let task = GuidedShot(title: "Angle 1", shot: Shot(id: currentID), isCompleted: true)
        let local = metadata(shots: [prior, current], guidedShots: [task])
        let remote = metadata(shots: [current], guidedShots: [task])

        XCTAssertTrue(DraftCheckpointPolicy.canReplaceCarryForwardDraftMetadata(
            local: local, snapshot: remote, expectedBucket: "test-media"
        ))

        let unsentCurrent = shot(id: UUID(), bucket: nil, path: nil,
                                 checksum: nil, state: "pending")
        XCTAssertFalse(DraftCheckpointPolicy.canReplaceCarryForwardDraftMetadata(
            local: metadata(shots: [prior, current, unsentCurrent], guidedShots: [task]),
            snapshot: remote, expectedBucket: "test-media"
        ))
    }

    func testReturnedRetakeKeepsOneStableGuidedRowAndAllPendingAngles() {
        let predecessorID = UUID()
        let stableTaskID = UUID()
        let photoID = UUID()
        var uploaded = shot(
            id: photoID, bucket: "test-media", path: storagePath(sessionID: sessionID, shotID: photoID),
            checksum: String(repeating: "a", count: 64), state: "uploaded"
        )
        uploaded.supersedesShotID = predecessorID
        let duplicate = GuidedShot(
            id: predecessorID, title: "Angle 1", building: "B1",
            targetElevation: "N", detailType: "Overview", angleIndex: 1,
            shot: Shot(id: photoID), isCompleted: true
        )
        let stable = GuidedShot(
            id: stableTaskID, title: "Angle 1", building: "B1",
            targetElevation: "N", detailType: "Overview", angleIndex: 1,
            shot: Shot(id: photoID), isCompleted: true
        )
        let pending = (2...5).map { angle in
            GuidedShot(title: "Angle \(angle)", building: "B1", targetElevation: "N",
                       detailType: "Overview", angleIndex: angle)
        }
        let result = DraftCheckpointPolicy.cloudRecoverableMetadata(
            metadata(shots: [uploaded], guidedShots: [duplicate, stable] + pending),
            expectedBucket: "test-media"
        )
        XCTAssertEqual(result.guidedShots.count, 5)
        XCTAssertEqual(result.guidedShots.first?.id, stableTaskID)
        XCTAssertEqual(result.guidedShots.filter { $0.shot?.id == photoID }.count, 1)
        XCTAssertEqual(result.guidedShots.filter { $0.shot == nil }.count, 4)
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
