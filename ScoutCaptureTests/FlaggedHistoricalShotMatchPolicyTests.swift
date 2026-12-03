import XCTest
@testable import ScoutCapture

final class FlaggedHistoricalShotMatchPolicyTests: XCTestCase {
    private func shot(session: Session, issueID: UUID?, timestamp: TimeInterval) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: timestamp),
            updatedAt: Date(timeIntervalSince1970: timestamp),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: false, isFlagged: true,
            issueID: issueID, issueStatus: "active",
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func metadata(session: Session, shots: [ShotMetadata]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: shots, issues: []
        )
    }

    func testLinkedPhotoPrecedesNewerPhotoForSameIssue() {
        let session = Session(propertyID: UUID())
        let issueID = UUID()
        let linked = shot(session: session, issueID: issueID, timestamp: 100)
        let newer = shot(session: session, issueID: issueID, timestamp: 200)
        let observation = Observation(
            id: issueID, propertyID: session.propertyID, statement: "Test",
            linkedShotID: linked.shotID
        )

        let match = FlaggedHistoricalShotMatchPolicy().mostRecent(
            in: metadata(session: session, shots: [newer, linked]),
            observation: observation, observationShotIDs: []
        )
        XCTAssertEqual(match?.shot.shotID, linked.shotID)
        XCTAssertEqual(match?.matchBy, "issueID")
    }

    func testShotIdentityFallbackRejectsOtherSession() {
        let session = Session(propertyID: UUID())
        let included = shot(session: session, issueID: nil, timestamp: 100)
        let other = shot(session: Session(propertyID: session.propertyID), issueID: nil, timestamp: 200)
        let observation = Observation(propertyID: session.propertyID, statement: "Test")

        let match = FlaggedHistoricalShotMatchPolicy().mostRecent(
            in: metadata(session: session, shots: [other, included]),
            observation: observation,
            observationShotIDs: [other.shotID, included.shotID]
        )
        XCTAssertEqual(match?.shot.shotID, included.shotID)
        XCTAssertEqual(match?.matchBy, "shotID")
    }
}
