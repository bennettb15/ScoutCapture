import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeIssueWriteRepository: IssueWriteRepository {
    private(set) var notes: [IssueNoteWrite] = []
    private(set) var insertedObservations: [ObservationReplayRow] = []
    private(set) var insertedUpdates: [ObservationUpdateReplayRow] = []
    private(set) var upsertedObservations: [ObservationReplayRow] = []
    private(set) var upsertedUpdates: [ObservationUpdateReplayRow] = []
    func syncDetails(_ change: IssueDetailsChange) async throws -> Bool { true }
    func addNote(_ note: IssueNoteWrite) async throws -> Bool {
        notes.append(note)
        return true
    }
    func insertObservation(_ row: ObservationReplayRow) async throws {
        insertedObservations.append(row)
    }
    func updateObservationLineage(_ row: ObservationReplayRow) async throws -> ObservationLineageConfirmation? {
        ObservationLineageConfirmation(id: row.id, orgID: row.orgID, propertyID: row.propertyID, status: row.status)
    }
    func insertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws {
        insertedUpdates.append(row)
    }
    func upsertObservation(_ row: ObservationReplayRow) async throws {
        upsertedObservations.append(row)
    }
    func upsertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws {
        upsertedUpdates.append(row)
    }
}

@MainActor
final class IssueWriteRepositoryTests: XCTestCase {
    func testGuidedNoteSavedOfflineReplaysOnceOnReconnectWithoutForegrounding() async throws {
        let suite = "GuidedReconnect-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "shadow_write_enabled")
        let store = LocalStore(testStorageRootURL: root)
        let org = UUID(), author = UUID(), shot = UUID()
        _ = try store.createOrganization(Organization(id: org, name: "Test"))
        let property = try store.createProperty(Property(orgId: org, name: "Test property"))
        let monitor = FakeConnectivityMonitor()
        let writer = FakeIssueWriteRepository()
        let app = AppState(localStore: store, userDefaults: defaults, connectivityMonitor: monitor,
                           environment: [:], issueWriteRepository: writer, disableCloudBackupForTests: true)
        defer { app.shutdown() }
        monitor.emit(false)
        for _ in 0..<100 where app.isNetworkAvailable { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertFalse(app.isNetworkAvailable)
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: org, name: "Test", role: "owner")],
            activeOrganizationID: org, ready: true
        )
        app._debugSetOfflineReplayEnvironmentForTests(activeOrganizationID: org, clientConfigured: true,
                                                      authenticatedUserID: author)
        app.properties = [property]
        let note = try app.enqueueNote("Check seal", propertyID: property.id, sessionID: UUID(),
                                       targetID: shot, guidedPhoto: true)
        await Task.yield()
        XCTAssertTrue(writer.notes.isEmpty)
        XCTAssertEqual(try store.fetchQueuedMutations().first?.status, .pending)
        monitor.emit(true)
        for _ in 0..<100 where writer.notes.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(writer.notes.count, 1)
        await app.retryPendingNotes(source: "app_issue_note_guided_open")
        XCTAssertEqual(writer.notes.map(\.id), [note.sourceActivityID])
        XCTAssertEqual(writer.notes.first?.issueID, shot)
        XCTAssertEqual(writer.notes.first?.createdBy, author)
        XCTAssertEqual(try store.fetchQueuedMutations().first?.status, .completed)
    }

    func testQueuedNoteUsesInjectedWriterWithStableIdentityOffline() async throws {
        let writer = FakeIssueWriteRepository()
        let suite = "IssueWriteRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            issueWriteRepository: writer, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let note = IssueNoteWrite(
            id: UUID(), organizationID: UUID(), propertyID: UUID(),
            issueID: UUID(), note: "Check flashing", createdBy: UUID(), createdAt: Date()
        )
        let saved = try await app._debugWriteIssueNoteForTests(note)
        XCTAssertTrue(saved)
        XCTAssertEqual(writer.notes, [note])
        var guided = note
        guided.guidedPhoto = true
        let guidedSaved = try await app._debugWriteIssueNoteForTests(guided)
        XCTAssertTrue(guidedSaved)
        XCTAssertEqual(writer.notes, [note, guided])
    }
    func testNormalizedReplayUsesInjectedWriterWithoutSupabaseClient() async throws {
        let writer = FakeIssueWriteRepository()
        let suite = "IssueReplayRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            issueWriteRepository: writer, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let orgID = UUID()
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Test", role: "owner")],
            activeOrganizationID: orgID, ready: true
        )
        let row = ObservationReplayRow(
            id: UUID(), orgID: orgID, propertyID: UUID(), sessionID: UUID(),
            shotID: nil, category: "flagged", status: "active",
            title: "Flashing", detail: "Check flashing", createdAt: Date(),
            updatedAt: Date(), updatedBy: nil
        )
        let result = try await app._debugInsertObservationRowsFailClosedForTests([row])
        XCTAssertEqual(result.insertedCount, 1)
        XCTAssertEqual(writer.insertedObservations, [row])
        let update = ObservationUpdateReplayRow(
            id: UUID(), orgID: orgID, propertyID: row.propertyID,
            observationID: row.id, sessionID: row.sessionID, shotID: nil,
            updateType: "status_changed", status: "active", message: nil,
            note: nil, priority: nil, trade: nil, capturedAt: nil,
            createdAt: Date(), updatedAt: Date(), updatedBy: nil
        )
        let fast = try await app._debugUpsertObservationLineageForTests(
            observation: row, update: update
        )
        XCTAssertEqual(fast.insertedObservationCount, 1)
        XCTAssertEqual(fast.insertedUpdateCount, 1)
        XCTAssertEqual(writer.upsertedObservations, [row])
        XCTAssertEqual(writer.upsertedUpdates, [update])
    }

}
