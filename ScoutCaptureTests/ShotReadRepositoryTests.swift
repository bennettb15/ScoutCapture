import XCTest
@testable import ScoutCapture

private final class EmptyShotReadTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class RecordingShotReader: ShotReadRepository {
    private(set) var storageLookup: (shotID: UUID, sessionID: UUID?, organizationID: UUID)?
    private(set) var finalizeByIDCalls = 0
    private(set) var finalizeByPathCalls = 0

    func divergence(organizationID: UUID) async throws -> [DivergenceRemoteShotRecord] { [] }
    func remoteOnlyDetails(organizationID: UUID) async throws -> [RemoteOnlySessionDetailShotRecord] { [] }
    func canonical(organizationID: UUID, sessionID: UUID?) async throws -> [CanonicalReadRemoteShotRecord] { [] }
    func identities(organizationID: UUID, sessionID: UUID?) async throws -> [ShotIdentityReadRecord] { [] }
    func identity(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotIdentityReadRecord? { nil }
    func finalizeReadiness(shotID: UUID, sessionID: UUID, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? {
        finalizeByIDCalls += 1
        return nil
    }
    func finalizeReadiness(storageBucket: String, storagePath: String, organizationID: UUID) async throws -> ShotFinalizeReadinessRecord? {
        finalizeByPathCalls += 1
        return nil
    }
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
    func testFinalizeReadinessRequiresAndUsesShotReader() async throws {
        let suite = "ShotFinalizeReader-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let orgID = UUID(), sessionID = UUID(), shotID = UUID()
        let missing = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("missing")),
            userDefaults: defaults, environment: [:], bundle: EmptyShotReadTestBundle(),
            disableCloudBackupForTests: true
        )
        defer { missing.shutdown() }
        do {
            _ = try await missing._debugFetchShotFinalizeReadinessForTests(
                shotID: shotID, sessionID: sessionID, orgID: orgID
            )
            XCTFail("Expected missing shot reader")
        } catch let error as AppState.ShotFinalizeReadError {
            XCTAssertEqual(error, .missingShotReader)
        }
        do {
            _ = try await missing._debugFetchShotFinalizeReadinessByPathForTests(
                storageBucket: "media", storagePath: "path.jpg", orgID: orgID
            )
            XCTFail("Expected missing shot reader for storage path")
        } catch let error as AppState.ShotFinalizeReadError {
            XCTAssertEqual(error, .missingShotReader)
        }

        let reader = RecordingShotReader()
        let injected = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("injected")),
            userDefaults: defaults, environment: [:], bundle: EmptyShotReadTestBundle(),
            shotReadRepository: reader, disableCloudBackupForTests: true
        )
        defer { injected.shutdown() }
        _ = try await injected._debugFetchShotFinalizeReadinessForTests(
            shotID: shotID, sessionID: sessionID, orgID: orgID
        )
        _ = try await injected._debugFetchShotFinalizeReadinessByPathForTests(
            storageBucket: "media", storagePath: "path.jpg", orgID: orgID
        )
        XCTAssertEqual(reader.finalizeByIDCalls, 1)
        XCTAssertEqual(reader.finalizeByPathCalls, 1)
    }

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
