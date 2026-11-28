import XCTest
@testable import ScoutCapture

@MainActor
private final class EmptyDraftCheckpointRepository: DraftCheckpointRepository {
    private(set) var fetchCount = 0

    func insert(_ row: AppState.SessionSnapshotUploadRow) async throws {}

    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [AppState.SessionSnapshotUploadRow] {
        fetchCount += 1
        return []
    }

    func count(sessionID: UUID) async throws -> Int { 0 }

    func claimRecoveredDraft(
        propertyID: UUID, sessionID: UUID, snapshotID: UUID, deviceID: String,
        missingOriginalShotCount: Int
    ) async throws -> String { "not_claimed" }
}

@MainActor
final class DraftCheckpointRepositoryTests: XCTestCase {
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
