import XCTest
@testable import ScoutCapture

private struct InMemoryGuidedConflictReader:
    CapturedIssueObservationReading, FlaggedAngleMetadataReading {
    let observations: [Observation]?
    let session: Session
    let metadata: SessionMetadata?

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        guard let observations else { throw NSError(domain: "Test", code: 1) }
        return observations
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] { [session] }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata else { throw NSError(domain: "Test", code: 2) }
        return metadata
    }
}

final class GuidedConflictEvidenceUseCaseTests: XCTestCase {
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

    private func shot(session: Session, isFlagged: Bool) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: isFlagged,
            issueID: isFlagged ? UUID() : nil, issueStatus: isFlagged ? "active" : nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testUsesFallbackObservationsAndKeepsOnlyActiveIssues() {
        let session = Session(propertyID: UUID())
        let active = Observation(propertyID: session.propertyID, status: .active)
        let resolved = Observation(propertyID: session.propertyID, status: .resolved)
        let reader = InMemoryGuidedConflictReader(
            observations: nil, session: session, metadata: nil
        )
        let result = GuidedConflictEvidenceUseCase(
            observationReader: reader, metadataReader: reader
        ).activeObservations(propertyID: session.propertyID, fallback: [active, resolved])
        XCTAssertEqual(result.map(\.id), [active.id])
    }

    func testIncludesIssueLinkedGuidedMetadataButNotOrdinaryGuidedPhotos() {
        let session = Session(propertyID: UUID())
        let linked = shot(session: session, isFlagged: true)
        let ordinary = shot(session: session, isFlagged: false)
        let reader = InMemoryGuidedConflictReader(
            observations: [], session: session,
            metadata: metadata(session: session, shots: [linked, ordinary])
        )
        let evidence = GuidedConflictEvidenceUseCase(
            observationReader: reader, metadataReader: reader
        ).suppressionEvidence(propertyID: session.propertyID, observations: [])
        XCTAssertTrue(evidence.shotIDs.contains(linked.shotID))
        XCTAssertFalse(evidence.shotIDs.contains(ordinary.shotID))
    }
}
