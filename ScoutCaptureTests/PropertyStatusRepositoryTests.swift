import XCTest
@testable import ScoutCapture

@MainActor
private final class FakePropertyStatusRepository: PropertyStatusRepository {
    let snapshot: PropertyStatusSnapshot
    private(set) var statusReadCount = 0
    private(set) var transitions: [(PropertyStatusTransition, UUID, UUID?, String)] = []

    init(snapshot: PropertyStatusSnapshot) { self.snapshot = snapshot }

    var discardReply: PropertyStatusSnapshot?
    private(set) var discarded: [UUID] = []
    func discardSavedDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot {
        discarded.append(sessionID)
        guard propertyID == snapshot.propertyID, deviceID == snapshot.ownerDeviceID,
              let discardReply else { throw CaptureLeaseError.unavailable }
        return discardReply
    }

    func rebuild(propertyID: UUID, reason: String) async throws -> PropertyStatusSnapshot { snapshot }
    func statuses(orgID: UUID, propertyIDs: [UUID]) async throws -> [PropertyStatusSnapshot] {
        statusReadCount += 1
        return orgID == snapshot.orgID && propertyIDs.contains(snapshot.propertyID) ? [snapshot] : []
    }
    func status(propertyID: UUID) async throws -> PropertyStatusSnapshot? {
        propertyID == snapshot.propertyID ? snapshot : nil
    }
    func upsertOccupancy(_ occupancy: PropertyOccupancyWrite) async throws { }
    func deleteOccupancy(orgID: UUID, propertyID: UUID) async throws { }
    func occupancy(orgID: UUID, propertyID: UUID) async throws -> PropertyOccupancySnapshot? { nil }
    func occupancies(orgID: UUID) async throws -> [PropertyOccupancySnapshot] { [] }
    func entryStatus(propertyID: UUID, sessionID: UUID?, deviceID: String) async throws -> PropertyEntrySnapshot? { nil }
    func releaseStaleLock(propertyID: UUID) async throws -> String { "already_unlocked" }
    func releaseLocalDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot { snapshot }
    func transition(_ operation: PropertyStatusTransition, propertyID: UUID,
        sessionID: UUID?, deviceID: String, reason: String) async throws -> PropertyStatusSnapshot? {
        transitions.append((operation, propertyID, sessionID, deviceID))
        return operation == .pendingExport ? nil : snapshot
    }
}

@MainActor
final class PropertyStatusRepositoryTests: XCTestCase {
    func testDiscardPreservesPhotosUntilExactServerConfirmation() async throws {
        let org = UUID(), property = UUID(), session = UUID(), user = UUID()
        let suite = "DiscardTests-\(session)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set("phone", forKey: "scoutcapture.deviceIdentifier.v1")
        let fm = FileManager.default
        let root = try FastRuntimePrototypeStoragePaths.draftsRootURL().appendingPathComponent("Drafts")
            .appendingPathComponent(property.uuidString)
        let visit = root.appendingPathComponent(session.uuidString)
        let photo = visit.appendingPathComponent("test.jpg")
        let metadata = visit.appendingPathComponent("meta.json")
        let sibling = root.appendingPathComponent("preserved")
        try fm.createDirectory(at: visit, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? fm.removeItem(at: root)
        }
        try Data("[]".utf8).write(to: metadata)
        try Data("photo".utf8).write(to: photo)
        try Data("previous".utf8).write(to: sibling)
        let index = FileFastRuntimeDraftIndexStore(indexURLOverride: root.appendingPathComponent("index.json"))
        try index.save([FastRuntimeSavedDraftSummary(propertyID: property, sessionID: session,
            orgID: org, sessionType: .fullDocumentation, ownerUserID: user, ownerEmail: nil,
            ownerDeviceID: "phone", createdAt: Date(), updatedAt: Date(), photoCount: 1,
            lastLocationMode: nil, lastMetadataContext: nil, draftRootPath: visit.path, metadataPath: metadata.path)])
        func status(_ phase: PropertyStatusPhase, _ id: UUID? = nil) -> PropertyStatusSnapshot {
            PropertyStatusSnapshot(propertyID: property, orgID: org, status: phase, activeSessionID: id,
                draftSessionID: id, pendingExportSessionID: nil, lastExportedSessionID: nil,
                ownerUserID: user, ownerDeviceID: "phone", heartbeatAt: nil,
                updatedAt: Date(), updatedBy: user, statusReason: nil, revision: 1)
        }
        let fake = FakePropertyStatusRepository(snapshot: status(.draft, session))
        let app = AppState(localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("store")),
            userDefaults: defaults, fastRuntimeDraftIndexStore: index, environment: [:],
            propertyStatusRepository: fake, disableCloudBackupForTests: true)
        defer { app.shutdown() }
        app._debugSetOfflineReplayEnvironmentForTests(activeOrganizationID: org,
            clientConfigured: false, authenticatedUserID: user)
        app._debugReplacePropertyStatusCacheWithoutReconcileForTests([fake.snapshot])
        await app.discardSavedCaptureDraft(propertyID: property, sessionID: UUID())
        XCTAssertTrue(fake.discarded.isEmpty)
        await app.discardSavedCaptureDraft(propertyID: property, sessionID: session)
        XCTAssertEqual(fake.discarded, [session])
        XCTAssertEqual(index.load()[property]?.sessionID, session)
        XCTAssertTrue(fm.fileExists(atPath: photo.path))
        fake.discardReply = status(.idle)
        await app.discardSavedCaptureDraft(propertyID: property, sessionID: session)
        XCTAssertNil(index.load()[property])
        XCTAssertFalse(fm.fileExists(atPath: photo.path))
        XCTAssertTrue(fm.fileExists(atPath: sibling.path))
        XCTAssertEqual(app.captureDeletionPolicy(for: property), .deleteProperty)
    }

    func testInjectedStatusReadAndTransitionNeedNoSupabaseClient() async throws {
        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let snapshot = PropertyStatusSnapshot(propertyID: propertyID, orgID: orgID,
            status: .draft, activeSessionID: nil, draftSessionID: sessionID,
            pendingExportSessionID: nil, lastExportedSessionID: nil,
            ownerUserID: nil, ownerDeviceID: "test-device", heartbeatAt: nil,
            updatedAt: Date(), updatedBy: nil, statusReason: "draft_saved", revision: 1)
        let fake = FakePropertyStatusRepository(snapshot: snapshot)
        let suiteName = "PropertyStatusRepositoryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName)),
            userDefaults: defaults,
            environment: [:],
            propertyStatusRepository: fake,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Test",
                role: "owner")], activeOrganizationID: orgID, ready: true)

        let fetched = try await app.fetchPropertyStatusRecord(propertyID: propertyID)
        XCTAssertEqual(fetched, snapshot)
        XCTAssertEqual(fake.statusReadCount, 1)

        let wrote = await app._debugPerformPropertyStatusTransitionForTests(.pendingExport,
            propertyID: propertyID, sessionID: sessionID)
        XCTAssertTrue(wrote)
        XCTAssertEqual(fake.transitions.count, 1)
        XCTAssertEqual(fake.transitions.first?.0, .pendingExport)
        XCTAssertEqual(fake.transitions.first?.1, propertyID)
        XCTAssertEqual(fake.transitions.first?.2, sessionID)
    }
}
