import Foundation
import XCTest
@testable import ScoutCapture

final class LegacyDraftRecoveryCandidateSelectorTests: XCTestCase {
    private let selector = LegacyDraftRecoveryCandidateSelector()

    private func shot(propertyID: UUID, sessionID: UUID, at time: TimeInterval,
                      lifecycle: ShotLifecycleState = .active) -> ShotMetadata {
        let date = Date(timeIntervalSince1970: time)
        return ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: date, updatedAt: date, building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: "shot.jpg",
            originalRelativePath: "Originals/shot.jpg", originalByteSize: 10,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil,
            lifecycleState: lifecycle
        )
    }

    private func metadata(session: Session, owner: UUID? = nil,
                          status: Session.Status = .draft, sealed: Bool = false,
                          shots: [ShotMetadata]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 1, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            capturedByUserID: owner, startedAt: session.startedAt, endedAt: nil,
            status: status, isBaselineSession: false, exportedAt: nil,
            isSealed: sealed, appVersion: "2.0", deviceModel: "iPhone",
            osVersion: "26", shots: shots, issues: []
        )
    }

    private func select(session: Session, metadata: SessionMetadata,
                        currentUserID: UUID? = nil, finalized: Bool = false,
                        indexedSessionID: UUID? = nil,
                        indexedNewestCapture: Date = .distantPast) -> [ShotMetadata]? {
        selector.capturedShots(
            session: session, metadata: metadata, propertyID: session.propertyID,
            currentUserID: currentUserID, wasFinalized: finalized,
            indexedSessionID: indexedSessionID,
            indexedNewestCapture: indexedNewestCapture
        )
    }

    func testSelectsActiveShotsAndExcludesHistoricalShots() {
        let session = Session(propertyID: UUID())
        let active = shot(propertyID: session.propertyID, sessionID: session.id, at: 20)
        let retired = shot(propertyID: session.propertyID, sessionID: session.id,
                           at: 30, lifecycle: .retired)
        let selected = select(session: session, metadata: metadata(
            session: session, shots: [retired, active]
        ))
        XCTAssertEqual(selected?.map(\.shotID), [active.shotID])
    }

    func testRejectsWrongOwnerCompletedSealedAndFinalizedDrafts() {
        let session = Session(propertyID: UUID())
        let original = shot(propertyID: session.propertyID, sessionID: session.id, at: 20)
        let owner = UUID()
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, owner: owner, shots: [original]
        ), currentUserID: UUID()))
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, status: .completed, shots: [original]
        )))
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, sealed: true, shots: [original]
        )))
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, shots: [original]
        ), finalized: true))
        XCTAssertNotNil(select(session: session, metadata: metadata(
            session: session, owner: owner, shots: [original]
        ), currentUserID: owner))
    }

    func testRejectsEmptySameIndexAndOlderCandidates() {
        let session = Session(propertyID: UUID())
        let original = shot(propertyID: session.propertyID, sessionID: session.id, at: 20)
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, shots: []
        )))
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, shots: [original]
        ), indexedSessionID: session.id))
        XCTAssertNil(select(session: session, metadata: metadata(
            session: session, shots: [original]
        ), indexedSessionID: UUID(), indexedNewestCapture: Date(timeIntervalSince1970: 20)))
        XCTAssertNotNil(select(session: session, metadata: metadata(
            session: session, shots: [original]
        ), indexedSessionID: UUID(), indexedNewestCapture: Date(timeIntervalSince1970: 19)))
    }
}
