import XCTest
@testable import ScoutCapture

private struct SummaryMetadataReader: FlaggedAngleMetadataReading {
    let sessions: [Session]
    let metadataBySessionID: [UUID: SessionMetadata]

    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "SummaryMetadataReader", code: 1)
        }
        return metadata
    }
}

final class FlaggedIssueMetadataSummaryUseCaseTests: XCTestCase {
    private func metadata(
        session: Session, issueID: UUID, angle: Int, trade: String?, updatedAt: Date
    ) -> SessionMetadata {
        let shot = ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100), updatedAt: updatedAt,
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle,
            trade: trade,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle
            ),
            isGuided: false, isFlagged: true, issueID: issueID, issueStatus: "active",
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        return SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
    }

    func testLatestUpdateWinsButBlankTradeDoesNotEraseEarlierTrade() {
        let propertyID = UUID()
        let issueID = UUID()
        let earlierSession = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100)
        )
        let laterSession = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200)
        )
        let reader = SummaryMetadataReader(
            sessions: [earlierSession, laterSession],
            metadataBySessionID: [
                earlierSession.id: metadata(
                    session: earlierSession, issueID: issueID, angle: 2,
                    trade: " Masonry ", updatedAt: Date(timeIntervalSince1970: 300)
                ),
                laterSession.id: metadata(
                    session: laterSession, issueID: issueID, angle: 1,
                    trade: "  ", updatedAt: Date(timeIntervalSince1970: 400)
                )
            ]
        )
        let summary = FlaggedIssueMetadataSummaryUseCase(reader: reader)

        XCTAssertEqual(summary.latestAngle(propertyID: propertyID, issueID: issueID), 1)
        XCTAssertEqual(summary.latestTrade(propertyID: propertyID, issueID: issueID), "Masonry")
        XCTAssertNil(summary.latestTrade(propertyID: propertyID, issueID: UUID()))
    }
}
