import XCTest
@testable import ScoutCapture

final class CaptureProfileLockPolicyTests: XCTestCase {
    private func session() -> Session {
        Session(
            propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 200)
        )
    }

    private func metadata(for session: Session, issues: [IssueMetadata]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: session.endedAt,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: issues
        )
    }

    func testIssueCreatedWithinUnlinkedSessionLocksProfile() {
        let target = session()
        let inside = Observation(
            propertyID: target.propertyID,
            createdAt: Date(timeIntervalSince1970: 150)
        )
        let outside = Observation(
            propertyID: target.propertyID,
            createdAt: Date(timeIntervalSince1970: 250)
        )

        XCTAssertTrue(CaptureProfileLockPolicy.hasLockingActivity(
            in: target, metadata: nil, observations: [inside]
        ))
        XCTAssertFalse(CaptureProfileLockPolicy.hasLockingActivity(
            in: target, metadata: nil, observations: [outside]
        ))
    }

    func testExplicitOtherSessionDoesNotUseTimestampFallbackButHistoryLinkLocks() {
        let target = session()
        let otherSessionID = UUID()
        let other = Observation(
            propertyID: target.propertyID, sessionID: otherSessionID,
            createdAt: Date(timeIntervalSince1970: 150)
        )
        let historyLinked = Observation(
            propertyID: target.propertyID, sessionID: otherSessionID,
            createdAt: Date(timeIntervalSince1970: 150),
            historyEvents: [ObservationHistoryEvent(sessionID: target.id, kind: .created)]
        )

        XCTAssertFalse(CaptureProfileLockPolicy.belongsToLockSession(other, session: target))
        XCTAssertTrue(CaptureProfileLockPolicy.belongsToLockSession(historyLinked, session: target))
    }

    func testActiveIssueMetadataLocksProfileWithoutLocalObservation() {
        let target = session()
        let metadata = metadata(
            for: target,
            issues: [IssueMetadata(issueID: UUID(), issueStatus: "active")]
        )
        XCTAssertTrue(CaptureProfileLockPolicy.hasLockingActivity(
            in: target, metadata: metadata, observations: []
        ))
    }
}
