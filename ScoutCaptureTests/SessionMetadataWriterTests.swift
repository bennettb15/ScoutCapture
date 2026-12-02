import XCTest
@testable import ScoutCapture

private final class RecordingSessionMetadataWriter: SessionMetadataWriting {
    let store: LocalStore
    private let lock = NSLock()
    private var ensuredSessionIDs: [UUID] = []
    private var savedProfiles: [String?] = []

    init(store: LocalStore) { self.store = store }

    func ensureSessionMetadata(for session: Session) throws {
        lock.lock()
        ensuredSessionIDs.append(session.id)
        lock.unlock()
        try store.ensureSessionMetadata(for: session)
    }

    func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
        lock.lock()
        savedProfiles.append(metadata.captureProfile)
        lock.unlock()
        try store.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: sessionID, metadata: metadata)
    }

    func didEnsure(_ sessionID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return ensuredSessionIDs.contains(sessionID)
    }

    func didSaveProfile(_ profile: CaptureProfile) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return savedProfiles.contains(profile.rawValue)
    }
}

@MainActor
final class SessionMetadataWriterTests: XCTestCase {
    func testSessionTypeAndCaptureProfileUseInjectedMetadataWriter() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-MetadataWriter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ScoutCapture-MetadataWriter-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let localStore = LocalStore(testStorageRootURL: root)
        let organization = Organization(name: "Metadata Writer Org")
        _ = try localStore.createOrganization(organization)
        let property = Property(orgId: organization.id, name: "Metadata Writer Test")
        _ = try localStore.createProperty(property)
        let writer = RecordingSessionMetadataWriter(store: localStore)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            sessionMetadataWriter: writer,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app.refreshProperties()
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organization.id, name: organization.name, role: "owner"
            )],
            activeOrganizationID: organization.id,
            ready: true
        )
        app.selectProperty(id: property.id)
        let started = try XCTUnwrap(app.startSession(skipPropertyStatusPreflight: true))
        let persisted = try XCTUnwrap(app.persistCurrentSessionType(.punchlistVisit))
        XCTAssertEqual(persisted.id, started.id)
        XCTAssertTrue(writer.didEnsure(started.id))

        XCTAssertTrue(app.setSessionCaptureProfileSnapshot(
            propertyID: property.id,
            sessionID: started.id,
            profile: .commercial
        ))
        XCTAssertTrue(writer.didSaveProfile(.commercial))
        let metadata = try localStore.loadSessionMetadata(propertyID: property.id, sessionID: started.id)
        XCTAssertEqual(metadata.captureProfile, CaptureProfile.commercial.rawValue)
    }
}
