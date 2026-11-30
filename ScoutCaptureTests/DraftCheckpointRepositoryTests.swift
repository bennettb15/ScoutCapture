import XCTest
@testable import ScoutCapture

@MainActor
private final class EmptyDraftCheckpointRepository: DraftCheckpointRepository {
    private(set) var fetchCount = 0
    private(set) var claimCount = 0

    func insert(_ row: AppState.SessionSnapshotUploadRow) async throws {}

    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [AppState.SessionSnapshotUploadRow] {
        fetchCount += 1
        return []
    }

    func claimOpenSavedDraftCapture(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String { "claimed" }

    func releaseSavedDraftCaptureOccupancy(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String { "released" }

    func count(sessionID: UUID) async throws -> Int { 0 }

    func claimRecoveredDraft(
        propertyID: UUID, sessionID: UUID, snapshotID: UUID, deviceID: String,
        missingOriginalShotCount: Int
    ) async throws -> String {
        claimCount += 1
        return "not_claimed"
    }
}

@MainActor
final class DraftCheckpointRepositoryTests: XCTestCase {
    private func assertRecoveryDeniedBeforeCheckpointLookup(
        signedInUserID: UUID,
        ownerUserID: UUID,
        heartbeatAt: Date
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DraftRecoveryOwnershipTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DraftRecoveryOwnershipTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")

        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let store = LocalStore(testStorageRootURL: root)
        _ = try store.createOrganization(Organization(id: orgID, name: "Recovery Test"))
        _ = try store.createProperty(Property(id: propertyID, orgId: orgID, name: "Recovery Property"))
        let repository = EmptyDraftCheckpointRepository()
        let appState = AppState(
            localStore: store,
            userDefaults: defaults,
            environment: [:],
            draftCheckpointRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Recovery Test", role: "admin")],
            activeOrganizationID: orgID,
            ready: true
        )
        appState._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID,
            authenticatedUserID: signedInUserID
        )
        appState._debugRefreshPropertiesLocallyForTests()
        appState._debugReplacePropertyStatusCacheWithoutReconcileForTests([
            AppState.PropertyStatusRecord(
                propertyID: propertyID,
                orgID: orgID,
                status: .draft,
                activeSessionID: sessionID,
                draftSessionID: sessionID,
                pendingExportSessionID: nil,
                lastExportedSessionID: nil,
                ownerUserID: ownerUserID,
                ownerDeviceID: "other-active-installation",
                heartbeatAt: heartbeatAt,
                updatedAt: heartbeatAt,
                updatedBy: ownerUserID,
                statusReason: "ownership_test",
                revision: 1
            )
        ])

        let recovered = await appState.tryRecoverVerifiedDraftForPropertyTap(propertyID: propertyID)
        XCTAssertFalse(recovered)
        XCTAssertEqual(repository.fetchCount, 0)
        XCTAssertEqual(repository.claimCount, 0)
    }

    func testDifferentAccountCannotStartDraftRecovery() async throws {
        try await assertRecoveryDeniedBeforeCheckpointLookup(
            signedInUserID: UUID(),
            ownerUserID: UUID(),
            heartbeatAt: Date(timeIntervalSinceNow: -15 * 60)
        )
    }

    func testRecentlySavedSameAccountDraftIsEligibleForExplicitMove() {
        let accountID = UUID()
        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID, orgID: orgID, status: .draft,
            activeSessionID: sessionID, draftSessionID: sessionID,
            pendingExportSessionID: nil, lastExportedSessionID: nil,
            ownerUserID: accountID, ownerDeviceID: "ipad-installation",
            heartbeatAt: Date(), updatedAt: Date(), updatedBy: accountID,
            statusReason: "saved_draft", revision: 1
        )
        XCTAssertTrue(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: accountID, deviceID: "iphone-installation"
        ))
        XCTAssertFalse(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: UUID(), deviceID: "iphone-installation"
        ))
        XCTAssertFalse(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: accountID, deviceID: "ipad-installation"
        ))
    }

    func testSnapshotLookupUsesInjectedRepositoryWithoutSupabaseClient() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DraftCheckpointRepositoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DraftCheckpointRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let repository = EmptyDraftCheckpointRepository()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:],
            draftCheckpointRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }

        let result = await appState.validateLatestSessionSnapshotRestoreDiagnostics()
        XCTAssertEqual(result.result, .noSnapshotFound)
        XCTAssertEqual(repository.fetchCount, 1)
    }
}
