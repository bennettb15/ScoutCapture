import XCTest
@testable import ScoutCapture

private final class InMemoryCaptureProfilePersistenceStore: CaptureProfilePersistenceStoring {
    var metadata: SessionMetadata?
    var snapshotSucceeded = true
    var calls: [String] = []
    var savedMetadata: SessionMetadata?
    var savedPreference: CaptureProfile?
    var savedDefault: CaptureProfile?

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        calls.append("read")
        guard let metadata else { throw NSError(domain: "CaptureProfileTest", code: 1) }
        return metadata
    }

    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        calls.append("fallback")
        savedMetadata = metadata
    }

    func setSessionCaptureProfileSnapshot(propertyID: UUID, sessionID: UUID, profile: CaptureProfile) -> Bool {
        calls.append("snapshot")
        return snapshotSucceeded
    }

    func cameraSavePropertyCaptureProfilePreference(_ profile: CaptureProfile, for propertyID: UUID) {
        calls.append("preference")
        savedPreference = profile
    }

    func setPropertyCaptureProfileDefault(propertyID: UUID, profile: CaptureProfile) -> Bool {
        calls.append("default")
        savedDefault = profile
        return true
    }
}

final class CaptureProfilePersistenceUseCaseTests: XCTestCase {
    private func metadata(session: Session) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
    }

    func testSnapshotWritesSessionThenPropertyPreferenceAndDefault() {
        let session = Session(propertyID: UUID())
        let store = InMemoryCaptureProfilePersistenceStore()
        store.metadata = metadata(session: session)

        let useCase = CaptureProfilePersistenceUseCase(store: store)
        let updated = useCase.persistSession(
            propertyID: session.propertyID, sessionID: session.id,
            profile: .commercial, previousPropertyProfile: .residential
        )
        useCase.persistProperty(propertyID: session.propertyID, profile: .commercial)

        XCTAssertEqual(updated?.captureProfile, CaptureProfile.commercial.rawValue)
        XCTAssertEqual(store.calls, ["read", "snapshot", "preference", "default"])
        XCTAssertEqual(store.savedPreference, .commercial)
        XCTAssertEqual(store.savedDefault, .commercial)
    }

    func testFailedSnapshotFallsBackToSessionMetadataSave() {
        let session = Session(propertyID: UUID())
        let store = InMemoryCaptureProfilePersistenceStore()
        store.metadata = metadata(session: session)
        store.snapshotSucceeded = false

        let useCase = CaptureProfilePersistenceUseCase(store: store)
        _ = useCase.persistSession(
            propertyID: session.propertyID, sessionID: session.id,
            profile: .commercial, previousPropertyProfile: nil
        )
        useCase.persistProperty(propertyID: session.propertyID, profile: .commercial)

        XCTAssertEqual(store.calls, ["read", "snapshot", "fallback", "preference", "default"])
        XCTAssertEqual(store.savedMetadata?.captureProfile, CaptureProfile.commercial.rawValue)
    }

    func testMissingSessionMetadataDoesNotChangePropertyProfile() {
        let session = Session(propertyID: UUID())
        let store = InMemoryCaptureProfilePersistenceStore()

        let updated = CaptureProfilePersistenceUseCase(store: store).persistSession(
            propertyID: session.propertyID, sessionID: session.id,
            profile: .commercial, previousPropertyProfile: nil
        )

        XCTAssertNil(updated)
        XCTAssertEqual(store.calls, ["read"])
    }
}
