import XCTest
@testable import ScoutCapture

private final class InMemorySessionActionsSummaryReader: SessionActionsSummaryReading {
    var calls: [String] = []
    var captureCount = 3
    var shots: [ShotMetadata] = []
    var prior = FollowUpPhotoIdentities(
        guidedShotKeys: [], guidedShotIDs: [], flaggedIssueIDs: []
    )
    var replacementIDs: Set<UUID> = []

    func sessionActionsHasBaseline(propertyID: UUID) -> Bool {
        calls.append("baseline")
        return true
    }

    func sessionActionsMaterialCaptureCount(for session: Session) -> Int {
        calls.append("count")
        return captureCount
    }

    func sessionActionsCurrentShots(propertyID: UUID, sessionID: UUID) -> [ShotMetadata] {
        calls.append("shots")
        return shots
    }

    func sessionActionsPriorPhotoIdentities(propertyID: UUID, sessionID: UUID) -> FollowUpPhotoIdentities {
        calls.append("prior")
        return prior
    }

    func sessionActionsGuidedReplacementShotIDs(
        propertyID: UUID, priorGuidedShotIDs: Set<UUID>
    ) -> Set<UUID> {
        calls.append("replacement")
        return replacementIDs
    }
}

final class SessionActionsSummaryUseCaseTests: XCTestCase {
    private func shot(session: Session, captureKind: String?) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: false, isFlagged: false, issueID: nil, issueStatus: nil,
            captureKind: captureKind, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testFollowUpAssemblesRetakenAndAddedCounts() {
        let session = Session(propertyID: UUID(), fullDocumentationMode: .followUp)
        let reader = InMemorySessionActionsSummaryReader()
        reader.shots = [shot(session: session, captureKind: "retake"),
                        shot(session: session, captureKind: "captured")]
        let result = SessionActionsSummaryUseCase(reader: reader).summary(
            for: session, propertyID: session.propertyID,
            guidedRemainingCount: 2, flaggedRemainingCount: 1,
            hasPendingSelectedPhoto: false
        )

        XCTAssertEqual(result.currentSessionCaptureCount, 3)
        XCTAssertEqual(result.retakenPhotoCount, 1)
        XCTAssertEqual(result.addedPhotoCount, 2)
        XCTAssertEqual(result.guidedRemainingCount, 2)
        XCTAssertEqual(result.flaggedRemainingCount, 1)
        XCTAssertEqual(reader.calls, ["count", "prior", "replacement", "shots", "baseline"])
    }

    func testNormalSessionSkipsPriorPhotoReads() {
        let session = Session(propertyID: UUID())
        let reader = InMemorySessionActionsSummaryReader()
        let result = SessionActionsSummaryUseCase(reader: reader).summary(
            for: session, propertyID: session.propertyID,
            guidedRemainingCount: 0, flaggedRemainingCount: 0,
            hasPendingSelectedPhoto: false
        )

        XCTAssertEqual(result.retakenPhotoCount, 0)
        XCTAssertEqual(result.addedPhotoCount, 3)
        XCTAssertEqual(reader.calls, ["count", "baseline"])
    }
}
