import XCTest
@testable import ScoutCapture

private final class InMemoryFlaggedFieldStore: FlaggedShotFieldMetadataStoring {
    var sessions: [Session] = []
    var metadataByID: [UUID: SessionMetadata] = [:]
    var savedSessionIDs: [UUID] = []
    var scheduledSessionIDs: [UUID] = []
    var failSave = false

    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataByID[sessionID] else {
            throw NSError(domain: "InMemoryFlaggedFieldStore", code: 1)
        }
        return metadata
    }

    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        if failSave { throw NSError(domain: "InMemoryFlaggedFieldStore", code: 2) }
        metadataByID[sessionID] = metadata
        savedSessionIDs.append(sessionID)
    }

    func scheduleFlaggedShotFieldWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduledSessionIDs.append(sessionID)
    }
}

final class FlaggedShotFieldOverrideUseCaseTests: XCTestCase {
    private func metadata(session: Session, shotID: UUID) -> SessionMetadata {
        let shot = ShotMetadata(
            shotID: shotID, propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: false, isFlagged: true, issueID: UUID(), issueStatus: "active",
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

    func testUpdatesFirstMatchingSessionAndSchedulesSync() {
        let propertyID = UUID()
        let shotID = UUID()
        let older = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 1))
        let newer = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 2))
        let store = InMemoryFlaggedFieldStore()
        store.sessions = [older, newer]
        store.metadataByID = [
            older.id: metadata(session: older, shotID: shotID),
            newer.id: metadata(session: newer, shotID: UUID())
        ]
        let now = Date(timeIntervalSince1970: 300)

        let updated = FlaggedShotFieldOverrideUseCase(store: store).apply(
            propertyID: propertyID, sessionID: nil, shotID: shotID,
            normalizedPriority: "Medium", trade: " Masonry ", now: now
        )

        XCTAssertTrue(updated)
        XCTAssertEqual(store.savedSessionIDs, [older.id])
        XCTAssertEqual(store.scheduledSessionIDs, [older.id])
        XCTAssertEqual(store.metadataByID[older.id]?.shots.first?.priority, "Medium")
        XCTAssertEqual(store.metadataByID[older.id]?.shots.first?.trade, "Masonry")
        XCTAssertEqual(store.metadataByID[older.id]?.shots.first?.updatedAt, now)
        XCTAssertNil(store.metadataByID[newer.id]?.shots.first?.trade)
    }

    func testFailedSaveDoesNotScheduleSync() {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let shotID = UUID()
        let store = InMemoryFlaggedFieldStore()
        store.sessions = [session]
        store.metadataByID = [session.id: metadata(session: session, shotID: shotID)]
        store.failSave = true

        let updated = FlaggedShotFieldOverrideUseCase(store: store).apply(
            propertyID: propertyID, sessionID: session.id, shotID: shotID,
            normalizedPriority: "High", trade: "Masonry"
        )
        XCTAssertFalse(updated)
        XCTAssertTrue(store.scheduledSessionIDs.isEmpty)
    }
}
