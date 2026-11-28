import XCTest
@testable import ScoutCapture

@MainActor
private final class RecordingShotReader: ShotReadRepository {
    private(set) var storageLookup: (shotID: UUID, sessionID: UUID?, organizationID: UUID)?

    func divergence(organizationID: UUID) async throws -> [DivergenceRemoteShotRecord] { [] }
    func remoteOnlyDetails(organizationID: UUID) async throws -> [RemoteOnlySessionDetailShotRecord] { [] }
    func canonical(organizationID: UUID, sessionID: UUID?) async throws -> [CanonicalReadRemoteShotRecord] { [] }
    func identities(organizationID: UUID, sessionID: UUID?) async throws -> [ShotIdentityReadRecord] { [] }
    func identity(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotIdentityReadRecord? { nil }
    func finalizeReadiness(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? { nil }
    func finalizeReadiness(storageBucket: String, storagePath: String, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? { nil }
    func storageMetadata(shotID: UUID, sessionID: UUID?, organizationID: UUID) async throws -> ShotStorageReadRecord? {
        storageLookup = (shotID, sessionID, organizationID)
        return nil
    }
    func reportPackageShots(propertyID: UUID, sessionID: UUID) async throws -> [ShotStorageReadRecord] { [] }
    func metadata(organizationID: UUID, propertyID: UUID, sessionID: UUID) async throws -> [RemoteShotMetadataRecord] { [] }
    func metadataPage(organizationID: UUID, propertyID: UUID, offset: Int, pageSize: Int) async throws -> [RemoteShotMetadataRecord] { [] }
}

final class ShotReadRepositoryTests: XCTestCase {
    @MainActor
    func testShotStorageLookupUsesInjectedReaderWithoutSupabaseClient() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShotReadRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "ShotReadRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "supabase_property_read_enabled")

        let reader = RecordingShotReader()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:],
            shotReadRepository: reader,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        let organizationID = UUID()
        let sessionID = UUID()
        let shotID = UUID()
        appState._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: organizationID,
            clientConfigured: false,
            authenticated: true
        )

        let row = try await appState.fetchShotStorageMetadataFromSupabase(sessionID: sessionID, shotID: shotID)
        XCTAssertNil(row)
        XCTAssertEqual(reader.storageLookup?.shotID, shotID)
        XCTAssertEqual(reader.storageLookup?.sessionID, sessionID)
        XCTAssertEqual(reader.storageLookup?.organizationID, organizationID)
    }
}
