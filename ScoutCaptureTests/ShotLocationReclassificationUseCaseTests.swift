import XCTest
@testable import ScoutCapture

private final class InMemoryShotLocationStore: ShotLocationMetadataStoring {
    let sessions: [Session]
    var metadataBySessionID: [UUID: SessionMetadata]
    var savedSessionIDs: [UUID] = []
    var scheduledSessionIDs: [UUID] = []

    init(sessions: [Session], metadataBySessionID: [UUID: SessionMetadata]) {
        self.sessions = sessions
        self.metadataBySessionID = metadataBySessionID
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] {
        sessions.filter { $0.propertyID == propertyID }
    }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "InMemoryShotLocationStore", code: 1)
        }
        return metadata
    }

    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        metadataBySessionID[sessionID] = metadata
        savedSessionIDs.append(sessionID)
    }

    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduledSessionIDs.append(sessionID)
    }
}

final class ShotLocationReclassificationUseCaseTests: XCTestCase {
    private func makeShot(propertyID: UUID, sessionID: UUID, shotID: UUID) -> ShotMetadata {
        ShotMetadata(
            shotID: shotID, propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func makeMetadata(session: Session, shot: ShotMetadata) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
    }

    func testUpdatesEverySessionContainingShotThroughStore() {
        let propertyID = UUID()
        let shotID = UUID()
        let first = Session(propertyID: propertyID)
        let second = Session(propertyID: propertyID)
        let unrelated = Session(propertyID: propertyID)
        let store = InMemoryShotLocationStore(
            sessions: [first, second, unrelated],
            metadataBySessionID: [
                first.id: makeMetadata(session: first, shot: makeShot(
                    propertyID: propertyID, sessionID: first.id, shotID: shotID
                )),
                second.id: makeMetadata(session: second, shot: makeShot(
                    propertyID: propertyID, sessionID: second.id, shotID: shotID
                )),
                unrelated.id: makeMetadata(session: unrelated, shot: makeShot(
                    propertyID: propertyID, sessionID: unrelated.id, shotID: UUID()
                ))
            ]
        )

        let changed = ShotLocationReclassificationUseCase(store: store).apply(
            propertyID: propertyID, shotID: shotID,
            building: "B2", elevation: "South", detailType: "Sidewalk", angleIndex: 2,
            isGuided: true, issueID: nil, issueStatus: nil, captureKind: nil
        )

        XCTAssertEqual(changed, 2)
        XCTAssertEqual(Set(store.savedSessionIDs), [first.id, second.id])
        XCTAssertEqual(Set(store.scheduledSessionIDs), [first.id, second.id])
        XCTAssertEqual(store.metadataBySessionID[first.id]?.shots.first?.detailType, "Sidewalk")
        XCTAssertEqual(store.metadataBySessionID[second.id]?.shots.first?.angleIndex, 2)
        XCTAssertEqual(store.metadataBySessionID[unrelated.id]?.shots.first?.detailType, "Overview")
    }
}
