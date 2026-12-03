import XCTest
@testable import ScoutCapture

private final class InMemoryFlaggedReclassificationStore:
    FlaggedIssueEditStoring, FlaggedAngleMetadataReading, ShotLocationMetadataStoring {
    var observations: [Observation]
    let session: Session
    var metadata: SessionMetadata
    var events: [String] = []
    var failIssueSave = false

    init(observation: Observation, session: Session, metadata: SessionMetadata) {
        observations = [observation]
        self.session = session
        self.metadata = metadata
    }

    func loadObservations(propertyID: UUID) throws -> [Observation] { observations }

    func saveObservation(_ observation: Observation) throws -> Observation {
        if failIssueSave { throw NSError(domain: "Test", code: 1) }
        events.append("issue")
        observations[0] = observation
        return observation
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] { [session] }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        metadata
    }

    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        events.append("metadata")
        self.metadata = metadata
    }

    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        events.append("schedule")
    }
}

final class FlaggedIssueReclassificationUseCaseTests: XCTestCase {
    private func fixture() -> (store: InMemoryFlaggedReclassificationStore, shotID: UUID) {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let shotID = UUID()
        let photo = Shot(id: shotID)
        let observation = Observation(
            propertyID: propertyID, sessionID: session.id, statement: "Issue",
            linkedShotID: shotID, building: "B1", targetElevation: "North",
            detailType: "Overview", targetAngleIndex: 1, shots: [photo]
        )
        let shot = ShotMetadata(
            shotID: shotID, propertyID: propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: false, isFlagged: true, issueID: observation.id, issueStatus: "active",
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
        return (InMemoryFlaggedReclassificationStore(
            observation: observation, session: session, metadata: metadata
        ), shotID)
    }

    func testSavesIssueBeforeUpdatingAndSchedulingShotMetadata() throws {
        let fixture = fixture()
        let store = fixture.store
        let changed = try FlaggedIssueReclassificationUseCase(
            issueStore: store, angleReader: store, shotStore: store
        ).reclassify(
            propertyID: store.session.propertyID, sessionID: store.session.id,
            issueID: store.observations[0].id,
            building: "B1", elevation: "South", detailType: "Sidewalk"
        )

        XCTAssertTrue(changed)
        XCTAssertEqual(store.events, ["issue", "metadata", "schedule"])
        XCTAssertEqual(store.observations[0].targetElevation, "South")
        XCTAssertEqual(store.metadata.shots[0].elevation, "South")
        XCTAssertEqual(store.metadata.shots[0].detailType, "Sidewalk")
        XCTAssertEqual(store.metadata.shots[0].shotID, fixture.shotID)
    }

    func testFailedIssueSaveDoesNotUpdateShotMetadata() {
        let store = fixture().store
        store.failIssueSave = true
        XCTAssertThrowsError(try FlaggedIssueReclassificationUseCase(
            issueStore: store, angleReader: store, shotStore: store
        ).reclassify(
            propertyID: store.session.propertyID, sessionID: store.session.id,
            issueID: store.observations[0].id,
            building: "B1", elevation: "South", detailType: "Sidewalk"
        ))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.metadata.shots[0].elevation, "North")
    }
}
