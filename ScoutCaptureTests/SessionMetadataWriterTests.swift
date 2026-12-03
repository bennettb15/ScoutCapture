import XCTest
@testable import ScoutCapture

private final class RecordingSessionMetadataWriter: SessionMetadataWriting {
    let store: LocalStore
    private let lock = NSLock()
    private var ensuredSessionIDs: [UUID] = []
    private var savedProfiles: [String?] = []
    private var syncedIssueIDs: [UUID] = []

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

    func syncFlaggedObservationUpdateToSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation, shotID: UUID?,
        trade: String?, activeCaptureKind: String, updatedAt: Date
    ) throws {
        lock.lock()
        syncedIssueIDs.append(observation.id)
        lock.unlock()
        _ = try store.syncFlaggedObservationUpdateToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, observation: observation,
            shotID: shotID, trade: trade, activeCaptureKind: activeCaptureKind, updatedAt: updatedAt
        )
    }

    func didEnsure(_ sessionID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return ensuredSessionIDs.contains(sessionID)
    }

    func didSaveProfile(_ profile: CaptureProfile) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return savedProfiles.contains(profile.rawValue)
    }

    func saveCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return savedProfiles.count
    }

    func didSyncIssue(_ issueID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return syncedIssueIDs.contains(issueID)
    }
}

private final class RecordingSessionMetadataReader: SessionMetadataReading {
    let store: LocalStore
    private let lock = NSLock()
    private var loadedSessionIDs: [UUID] = []

    init(store: LocalStore) { self.store = store }

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID, observations: [Observation]?) throws -> SessionMetadata {
        lock.lock()
        loadedSessionIDs.append(sessionID)
        lock.unlock()
        return try store.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID, observations: observations)
    }

    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID] {
        try store.fetchSessionMetadataIDs(propertyID: propertyID)
    }

    func didLoad(_ sessionID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return loadedSessionIDs.contains(sessionID)
    }

    func loadCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return loadedSessionIDs.count
    }
}

@MainActor
final class SessionMetadataWriterTests: XCTestCase {
    func testSessionTypeAndCaptureProfileUseInjectedMetadataPorts() throws {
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
        let reader = RecordingSessionMetadataReader(store: localStore)
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            sessionMetadataWriter: writer,
            sessionMetadataReader: reader,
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
        XCTAssertTrue(reader.didLoad(started.id))
        XCTAssertEqual(try app.cameraSessionMetadata(propertyID: property.id, sessionID: started.id).captureProfile,
                       CaptureProfile.commercial.rawValue)
        let cameraSaveCount = writer.saveCount()
        let cameraMetadata = try app.cameraSessionMetadata(propertyID: property.id, sessionID: started.id)
        try app.cameraSaveSessionMetadata(propertyID: property.id, sessionID: started.id, metadata: cameraMetadata)
        XCTAssertEqual(writer.saveCount(), cameraSaveCount + 1)
        let metadata = try localStore.loadSessionMetadata(propertyID: property.id, sessionID: started.id)
        XCTAssertEqual(metadata.captureProfile, CaptureProfile.commercial.rawValue)
        let issue = Observation(propertyID: property.id, statement: "Camera issue sync")
        try app.cameraSyncFlaggedObservationToSessionMetadata(
            propertyID: property.id, sessionID: started.id, observation: issue,
            shotID: nil, trade: "Masonry", activeCaptureKind: "follow_up_capture"
        )
        XCTAssertTrue(writer.didSyncIssue(issue.id))
        XCTAssertTrue(
            try localStore.loadSessionMetadata(propertyID: property.id, sessionID: started.id)
                .issues.contains(where: { $0.issueID == issue.id })
        )
        let readsBeforeViewer = reader.loadCount()
        XCTAssertEqual(app.photoViewerShotMetadata(propertyID: property.id, sessionID: started.id).count,
                       metadata.shots.count)
        XCTAssertEqual(reader.loadCount(), readsBeforeViewer + 1)
    }
}
