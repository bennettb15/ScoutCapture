import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotActorPolicyTests: XCTestCase {
    private let propertyID = UUID()
    private let sessionID = UUID()

    private func metadata(shots: [ShotMetadata] = [], capturedBy: UUID? = nil) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12,
            propertyID: propertyID,
            sessionID: sessionID,
            propertyNameAtCapture: "Test property",
            propertyNameAtExport: nil,
            capturedByUserID: capturedBy,
            startedAt: Date(timeIntervalSinceReferenceDate: 100),
            endedAt: nil,
            status: .draft,
            isBaselineSession: false,
            exportedAt: nil,
            appVersion: "test",
            deviceModel: "test",
            osVersion: "test",
            shots: shots,
            issues: []
        )
    }

    private func shot(id: UUID, at time: TimeInterval, capturedBy: UUID?, email: String?) -> ShotMetadata {
        ShotMetadata(
            shotID: id, propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSinceReferenceDate: time),
            updatedAt: Date(timeIntervalSinceReferenceDate: time),
            capturedByUserID: capturedBy, capturedByEmail: email,
            building: "B1", elevation: "N", detailType: "Overview", angleIndex: 1,
            shotKey: "B1|N|Overview|1", isGuided: false, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: nil, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testEarliestShotIdentityWinsOverSessionAndAuthenticatedFallback() {
        let earliestUser = UUID()
        let sessionUser = UUID()
        let fallbackUser = UUID()
        let laterShot = shot(id: UUID(), at: 200, capturedBy: UUID(), email: "later@example.com")
        let earliestShot = shot(id: UUID(), at: 100, capturedBy: earliestUser, email: " first@example.com ")
        let actor = SessionSnapshotActorPolicy.resolve(
            metadata: metadata(shots: [laterShot, earliestShot], capturedBy: sessionUser),
            fallbackUserID: fallbackUser, fallbackEmail: "fallback@example.com"
        )
        XCTAssertEqual(actor?.userID, earliestUser)
        XCTAssertEqual(actor?.email, "first@example.com")
    }

    func testStampFillsMissingCaptureFieldsAndPreservesExistingCaptureIdentity() {
        let originalCaptureUser = UUID()
        let uploadUser = UUID()
        let originalShot = shot(id: UUID(), at: 100, capturedBy: originalCaptureUser, email: "original@example.com")
        let actor = DraftCheckpointActorIdentity(userID: uploadUser, email: "upload@example.com")
        let stamped = SessionSnapshotActorPolicy.stamp(
            metadata(shots: [originalShot], capturedBy: originalCaptureUser), with: actor
        )
        XCTAssertEqual(stamped.capturedByUserID, originalCaptureUser)
        XCTAssertEqual(stamped.uploadedByUserID, uploadUser)
        XCTAssertEqual(stamped.shots.first?.capturedByUserID, originalCaptureUser)
        XCTAssertEqual(stamped.shots.first?.capturedByEmail, "original@example.com")
        XCTAssertEqual(stamped.shots.first?.uploadedByUserID, uploadUser)
        XCTAssertEqual(stamped.shots.first?.uploadedByEmail, "upload@example.com")
    }
}
