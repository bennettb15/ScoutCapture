import XCTest
@testable import ScoutCapture

private final class InMemoryCaptureProfileHistory: CaptureProfileHistoryReading {
    var propertyProfile: CaptureProfile?
    var sessions: [Session] = []
    var metadataBySessionID: [UUID: SessionMetadata] = [:]
    var readSessionIDs: [UUID] = []

    func storedPropertyCaptureProfile(propertyID: UUID) -> CaptureProfile? { propertyProfile }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        readSessionIDs.append(sessionID)
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "InMemoryCaptureProfileHistory", code: 1)
        }
        return metadata
    }
}

final class CaptureProfileInheritanceUseCaseTests: XCTestCase {
    private func metadata(session: Session, profile: String?) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            captureProfile: profile,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
    }

    func testPropertyProfileTakesPrecedenceOverSessionHistory() {
        let propertyID = UUID()
        let current = Session(propertyID: propertyID)
        let reader = InMemoryCaptureProfileHistory()
        reader.propertyProfile = .commercial
        reader.sessions = [current]

        XCTAssertEqual(CaptureProfileInheritanceUseCase(reader: reader).inheritedProfile(
            propertyID: propertyID, currentSessionID: current.id
        ), .commercial)
        XCTAssertTrue(reader.readSessionIDs.isEmpty)
    }

    func testNewestValidPriorSessionWinsAndCurrentSessionIsExcluded() {
        let propertyID = UUID()
        let older = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100)
        )
        let newer = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200)
        )
        let current = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 300)
        )
        let reader = InMemoryCaptureProfileHistory()
        reader.sessions = [older, current, newer]
        reader.metadataBySessionID = [
            older.id: metadata(session: older, profile: " Residential "),
            newer.id: metadata(session: newer, profile: "invalid"),
            current.id: metadata(session: current, profile: "commercial")
        ]

        XCTAssertEqual(CaptureProfileInheritanceUseCase(reader: reader).inheritedProfile(
            propertyID: propertyID, currentSessionID: current.id
        ), .residential)
        XCTAssertEqual(reader.readSessionIDs, [newer.id, older.id])
    }
}
