import XCTest
@testable import ScoutCapture

private final class InMemoryCaptureProfileActivity: CaptureProfileActivityReading {
    var sessions: [Session] = []
    var observations: [Observation] = []
    var metadataBySessionID: [UUID: SessionMetadata] = [:]
    var readSessionIDs: [UUID] = []

    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }
    func localObservations(propertyID: UUID) -> [Observation] { observations }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        readSessionIDs.append(sessionID)
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "InMemoryCaptureProfileActivity", code: 1)
        }
        return metadata
    }
}

final class CaptureProfileLockUseCaseTests: XCTestCase {
    private func metadata(session: Session, hasActiveIssue: Bool) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [],
            issues: hasActiveIssue
                ? [IssueMetadata(issueID: UUID(), issueStatus: "active")]
                : []
        )
    }

    func testCurrentMetadataIsUsedWithoutReadingItFromStorage() {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let reader = InMemoryCaptureProfileActivity()
        reader.sessions = [session]
        let current = metadata(session: session, hasActiveIssue: true)

        XCTAssertFalse(CaptureProfileLockUseCase(reader: reader).isUnlockAllowed(
            propertyID: propertyID, currentSessionID: session.id, currentMetadata: current
        ))
        XCTAssertTrue(reader.readSessionIDs.isEmpty)
    }

    func testEarlierSessionActivityLocksOtherwiseEmptyCurrentSession() {
        let propertyID = UUID()
        let current = Session(propertyID: propertyID)
        let prior = Session(propertyID: propertyID)
        let reader = InMemoryCaptureProfileActivity()
        reader.sessions = [current, prior]
        reader.metadataBySessionID[prior.id] = metadata(session: prior, hasActiveIssue: true)

        XCTAssertFalse(CaptureProfileLockUseCase(reader: reader).isUnlockAllowed(
            propertyID: propertyID,
            currentSessionID: current.id,
            currentMetadata: metadata(session: current, hasActiveIssue: false)
        ))
        XCTAssertEqual(reader.readSessionIDs, [prior.id])
    }
}
