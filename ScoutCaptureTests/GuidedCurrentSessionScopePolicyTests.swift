import XCTest
@testable import ScoutCapture

final class GuidedCurrentSessionScopePolicyTests: XCTestCase {
    private func metadata(session: Session, shotID: UUID) -> SessionMetadata {
        let shot = ShotMetadata(
            shotID: shotID, propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 120),
            updatedAt: Date(timeIntervalSince1970: 120),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        return SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: session.endedAt,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
    }

    func testCurrentPhotoRemainsCapturedWhenRecordedAndAvailable() {
        let session = Session(propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100))
        let photo = Shot(
            capturedAt: Date(timeIntervalSince1970: 120), imageLocalIdentifier: "/present.jpg"
        )
        let row = GuidedShot(title: "B1 N Overview", shot: photo)
        let result = GuidedCurrentSessionScopePolicy().scope(
            [row], sessionID: session.id, session: session,
            metadata: metadata(session: session, shotID: photo.id),
            photoAvailable: { $0 == "/present.jpg" }
        )
        XCTAssertEqual(result.first?.shot?.id, photo.id)
        XCTAssertEqual(result.first?.isCompleted, true)
    }

    func testEarlierPhotoBecomesPendingReferenceAndOldSkipClears() {
        let session = Session(propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100))
        let prior = Shot(
            capturedAt: Date(timeIntervalSince1970: 50), imageLocalIdentifier: "/prior.jpg"
        )
        let row = GuidedShot(
            title: "B1 N Overview", shot: prior, isCompleted: true,
            skipReason: .obstructed, skipSessionID: UUID()
        )
        let result = GuidedCurrentSessionScopePolicy().scope(
            [row], sessionID: session.id, session: session,
            metadata: metadata(session: session, shotID: UUID()),
            photoAvailable: { _ in true }
        )
        XCTAssertEqual(result.first?.isCompleted, false)
        XCTAssertEqual(result.first?.referenceImagePath, "/prior.jpg")
        XCTAssertEqual(result.first?.shot?.id, prior.id)
        XCTAssertNil(result.first?.skipReason)
    }

    func testUnavailableSessionClearsCurrentPhotoAndSkip() {
        let row = GuidedShot(
            title: "B1 N Overview", shot: Shot(imageLocalIdentifier: "/prior.jpg"),
            isCompleted: true, skipReason: .obstructed, skipSessionID: UUID()
        )
        let result = GuidedCurrentSessionScopePolicy().scope(
            [row], sessionID: nil, session: nil, metadata: nil,
            photoAvailable: { _ in true }
        )
        XCTAssertNil(result.first?.shot)
        XCTAssertEqual(result.first?.isCompleted, false)
        XCTAssertNil(result.first?.skipReason)
    }
}
