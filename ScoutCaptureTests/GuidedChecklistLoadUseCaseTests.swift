import XCTest
@testable import ScoutCapture

private final class InMemoryGuidedChecklistLoadStore: GuidedChecklistLoading {
    var currentSession: Session?
    var sessions: [Session] = []
    var guidedRows: [GuidedShot] = []
    var metadataBySession: [UUID: SessionMetadata] = [:]
    var existingPaths: Set<String> = []
    var savedRows: [GuidedShot]?
    var syncedRows: [GuidedShot]?

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] { guidedRows }
    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws { savedRows = shots }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataBySession[sessionID] else {
            throw NSError(domain: "Test", code: 1)
        }
        return metadata
    }
    func cameraSessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        URL(fileURLWithPath: "/test/\(sessionID.uuidString)", isDirectory: true)
    }
    func guidedReferenceFileExists(atPath path: String) -> Bool { existingPaths.contains(path) }
    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws {
        syncedRows = guidedShots
    }
}

final class GuidedChecklistLoadUseCaseTests: XCTestCase {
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

    private func shot(session: Session, shotID: UUID = UUID()) -> ShotMetadata {
        ShotMetadata(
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
    }

    private func load(
        from store: InMemoryGuidedChecklistLoadStore,
        sessionID: UUID,
        baselineSessionID: UUID? = nil
    ) -> [GuidedShot] {
        GuidedChecklistLoadUseCase(store: store).load(
            propertyID: store.sessions[0].propertyID,
            sessionID: sessionID,
            baselineSessionID: baselineSessionID,
            hasBaseline: baselineSessionID != nil,
            activeObservations: { [] },
            suppressionEvidence: { _ in LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence() },
            photoAvailable: { $0 == "/present.jpg" }
        )
    }

    func testExistingRowUsesCurrentSessionPhotoAndSyncsVisibleChecklist() {
        let session = Session(propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100))
        let photo = Shot(
            capturedAt: Date(timeIntervalSince1970: 120), imageLocalIdentifier: "/present.jpg"
        )
        let store = InMemoryGuidedChecklistLoadStore()
        store.currentSession = session
        store.sessions = [session]
        store.guidedRows = [GuidedShot(title: "B1 N Overview", shot: photo)]
        store.metadataBySession[session.id] = metadata(session: session, shots: [shot(session: session, shotID: photo.id)])

        let result = load(from: store, sessionID: session.id)

        XCTAssertEqual(result.first?.isCompleted, true)
        XCTAssertEqual(result.first?.shot?.id, photo.id)
        XCTAssertEqual(store.syncedRows?.map(\.id), result.map(\.id))
    }

    func testMissingChecklistRecoversFromCurrentSessionMetadata() {
        let session = Session(propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100))
        let captured = shot(session: session)
        let store = InMemoryGuidedChecklistLoadStore()
        store.currentSession = session
        store.sessions = [session]
        store.metadataBySession[session.id] = metadata(session: session, shots: [captured])

        let result = load(from: store, sessionID: session.id)

        XCTAssertEqual(result.map(\.id), [captured.shotID])
        XCTAssertEqual(result.first?.shot?.id, captured.shotID)
        XCTAssertEqual(store.savedRows?.map(\.id), [captured.shotID])
        XCTAssertEqual(store.syncedRows?.map(\.id), [captured.shotID])
    }

    func testMissingCurrentChecklistSeedsPendingBaselineRow() {
        let propertyID = UUID()
        let baseline = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100))
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200))
        let baselinePhoto = shot(session: baseline)
        let store = InMemoryGuidedChecklistLoadStore()
        store.currentSession = current
        store.sessions = [current, baseline]
        store.metadataBySession[baseline.id] = metadata(session: baseline, shots: [baselinePhoto])
        store.existingPaths = [
            store.cameraSessionFolderURL(propertyID: propertyID, sessionID: baseline.id)
                .appendingPathComponent("Originals/photo.jpg").path
        ]

        let result = load(from: store, sessionID: current.id, baselineSessionID: baseline.id)

        XCTAssertEqual(result.map(\.id), [baselinePhoto.shotID])
        XCTAssertNil(result.first?.shot)
        XCTAssertEqual(result.first?.isCompleted, false)
        XCTAssertEqual(store.savedRows?.map(\.id), [baselinePhoto.shotID])
        XCTAssertEqual(store.syncedRows?.map(\.id), [baselinePhoto.shotID])
    }
}
