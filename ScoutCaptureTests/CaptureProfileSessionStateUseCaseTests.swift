import XCTest
@testable import ScoutCapture

private final class InMemoryProfileSessionStateReader: CaptureProfileSessionStateReading {
    var sessions: [Session] = []
    var metadataBySessionID: [UUID: SessionMetadata] = [:]
    var observations: [Observation] = []
    var propertyProfile: CaptureProfile?

    func storedPropertyCaptureProfile(propertyID: UUID) -> CaptureProfile? { propertyProfile }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }
    func localObservations(propertyID: UUID) -> [Observation] { observations }
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "ProfileSessionStateTest", code: 1)
        }
        return metadata
    }
}

final class CaptureProfileSessionStateUseCaseTests: XCTestCase {
    private func metadata(session: Session, profile: CaptureProfile?) -> SessionMetadata {
        var metadata = SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
        metadata.captureProfile = profile?.rawValue
        return metadata
    }

    func testSessionProfileWinsOverPropertyPreferenceAndActivityLocksIt() {
        let session = Session(propertyID: UUID())
        let reader = InMemoryProfileSessionStateReader()
        reader.sessions = [session]
        reader.propertyProfile = .residential
        reader.metadataBySessionID[session.id] = metadata(session: session, profile: .commercial)
        reader.observations = [Observation(propertyID: session.propertyID, sessionID: session.id)]

        let state = CaptureProfileSessionStateUseCase(reader: reader).load(
            propertyID: session.propertyID, sessionID: session.id
        )
        XCTAssertEqual(state?.selectedProfile, .commercial)
        XCTAssertEqual(state?.propertyProfile, .residential)
        XCTAssertEqual(state?.sessionProfile, .commercial)
        XCTAssertEqual(state?.isLocked, true)
    }

    func testMissingSessionProfileInheritsLatestPriorSession() {
        let propertyID = UUID()
        let prior = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100))
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200))
        let reader = InMemoryProfileSessionStateReader()
        reader.sessions = [current, prior]
        reader.metadataBySessionID[current.id] = metadata(session: current, profile: nil)
        reader.metadataBySessionID[prior.id] = metadata(session: prior, profile: .commercial)

        let state = CaptureProfileSessionStateUseCase(reader: reader).load(
            propertyID: propertyID, sessionID: current.id
        )
        XCTAssertEqual(state?.selectedProfile, .commercial)
        XCTAssertNil(state?.sessionProfile)
        XCTAssertEqual(state?.isLocked, false)
    }

    func testMissingCurrentMetadataReturnsNoState() {
        let reader = InMemoryProfileSessionStateReader()
        XCTAssertNil(CaptureProfileSessionStateUseCase(reader: reader).load(
            propertyID: UUID(), sessionID: UUID()
        ))
    }
}
