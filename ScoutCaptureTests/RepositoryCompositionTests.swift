import XCTest
import Supabase
@testable import ScoutCapture

@MainActor
private final class ComposedProfileReader: UserProfileReadRepository {
    func profiles(userIDs: [UUID]) async throws -> [UserProfileReadRecord] { [] }
}

@MainActor
private final class ComposedActivityReader: ActivityEventRepository {
    let organizationID: UUID
    private(set) var reads = 0

    init(organizationID: UUID) { self.organizationID = organizationID }

    func organizationEvents(organizationID: UUID, limit: Int) async throws -> [ActivityEventRecord] {
        XCTAssertEqual(organizationID, self.organizationID)
        reads += 1
        return [ActivityEventRecord(
            id: UUID(), organizationID: organizationID, sessionID: nil,
            propertyID: nil, actorUserID: nil, eventType: "member.invited",
            payloadJSON: Data("{}".utf8), createdAt: Date()
        )]
    }
    func propertyEvents(organizationID: UUID, propertyID: UUID, limit: Int) async throws -> [ActivityEventRecord] { [] }
    func sessionEvents(organizationID: UUID, sessionIDs: [UUID], limit: Int) async throws -> [ActivityEventRecord] { [] }
    func insert(_ event: ActivityEventWrite) async throws { }
}

@MainActor
private final class RecordingBackendRuntimeBuilder: SupabaseBackendRuntimeBuilding {
    private(set) var clientBuildCount = 0
    private(set) var repositoryBuildCount = 0
    private let backend = SupabaseBackendRuntimeBuilder()

    func makeClient(configuration: SupabaseRuntimeConfiguration) -> SupabaseClient? {
        clientBuildCount += 1
        return backend.makeClient(configuration: configuration)
    }

    func makeRepositories(
        client: SupabaseClient,
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)?,
        userProfileReadOverride: (any UserProfileReadRepository)?
    ) -> AppRepositorySet {
        repositoryBuildCount += 1
        return backend.makeRepositories(
            client: client, configuration: configuration,
            authenticationOverride: authenticationOverride,
            userProfileReadOverride: userProfileReadOverride
        )
    }
}

private struct ForcedUnavailableBootstrapPlanner: BackendBootstrapPlanning {
    func disposition(
        flags: BackendFeatureFlags,
        configuration: SupabaseRuntimeConfiguration,
        hasAuthenticationOverride: Bool
    ) -> BackendBootstrapDisposition { .unavailable }
}

@MainActor
final class RepositoryCompositionTests: XCTestCase {
    func testLegacyMigrationStepsReportMissingAdapters() async throws {
        let suite = "LegacyMigrationReaders-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            backendBootstrapPlanner: ForcedUnavailableBootstrapPlanner(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        do {
            _ = try await app.runLegacyMigrationPreflight()
            XCTFail("Expected missing migration readers")
        } catch AppState.LegacyMigrationPreflightError.missingReadRepositories {
            // An unavailable backend is reported before any migration work begins.
        }
        do {
            _ = try await app.runLegacyMigrationStep2A()
            XCTFail("Expected missing Step 2A repositories")
        } catch AppState.LegacyMigrationStep2AError.missingStep2ARepositories {
            // Step 2A must not begin a ledger mutation without its adapters.
        }
        do {
            _ = try await app.runLegacyMigrationStep2BSlice1()
            XCTFail("Expected missing shot-row migration repositories")
        } catch AppState.LegacyMigrationStep2AError.missingStep2BShotRepositories {
            // Shot-row migration must not begin a ledger mutation without its adapters.
        }
        do {
            _ = try await app.runLegacyMigrationStep2BSlice2A()
            XCTFail("Expected missing media migration repositories")
        } catch AppState.LegacyMigrationStep2AError.missingStep2BMediaRepositories {
            // Media migration must not begin an upload without its adapters.
        }
        do {
            _ = try await app.runLegacyMigrationStep2BSlice2BReadiness()
            XCTFail("Expected missing readiness repositories")
        } catch AppState.LegacyMigrationStep2AError.missingStep2BReadinessRepositories {
            // Readiness must not begin a ledger mutation without its adapters.
        }
        do {
            _ = try await app.runLegacyMigrationStep2BSlice2BFinalize()
            XCTFail("Expected missing finalize repositories")
        } catch AppState.LegacyMigrationStep2AError.missingStep2BFinalizeRepositories {
            // Finalize must not change a ledger or shot row without its adapters.
        }
        let reportContext = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, ownerUserID: nil,
            ownerEmail: nil, ownerDeviceID: nil, createdAt: Date(),
            status: .completed, statusReason: nil
        )
        let dryRun = await app.runFastRuntimeReportPackageDryRun(context: reportContext)
        XCTAssertFalse(dryRun.isValid)
        XCTAssertTrue(dryRun.missingFields.contains("missing_report_package_repositories"))
    }

    func testAppBootstrapUsesInjectedDecisionBeforeBuildingClient() throws {
        let builder = RecordingBackendRuntimeBuilder()
        let suite = "RepositoryBootstrapTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "supabase_enabled")
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            environment: [
                "SCOUTCAPTURE_SUPABASE_URL": "http://127.0.0.1:54321",
                "SCOUTCAPTURE_SUPABASE_ANON_KEY": "test-anon-key"
            ],
            backendRuntimeBuilder: builder,
            backendBootstrapPlanner: ForcedUnavailableBootstrapPlanner(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        XCTAssertEqual(builder.clientBuildCount, 0)
        XCTAssertEqual(builder.repositoryBuildCount, 0)
        XCTAssertTrue(app.isAuthenticationReady)
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertFalse(app._debugOperationalMediaUploadAdaptersAvailableForTests())
    }

    func testAppBootstrapUsesInjectedBackendRuntimeBuilder() throws {
        let builder = RecordingBackendRuntimeBuilder()
        let suite = "RepositoryBuilderTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "supabase_enabled")
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            environment: [
                "SCOUTCAPTURE_SUPABASE_URL": "http://127.0.0.1:54321",
                "SCOUTCAPTURE_SUPABASE_ANON_KEY": "test-anon-key"
            ],
            backendRuntimeBuilder: builder,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        XCTAssertEqual(builder.clientBuildCount, 1)
        XCTAssertEqual(builder.repositoryBuildCount, 1)
    }

    func testSessionCaptureProfileGateUsesRepositoriesWithoutConcreteClient() throws {
        let client = SupabaseClient(
            supabaseURL: URL(string: "https://crcylkfymmbtlmnomjwd.supabase.co")!,
            supabaseKey: "test-anon-key"
        )
        let configuration = SupabaseRuntimeConfiguration(
            url: URL(string: "https://crcylkfymmbtlmnomjwd.supabase.co"),
            anonKey: "test-anon-key"
        )
        let repositories = SupabaseRepositoryComposition.make(
            client: client, configuration: configuration,
            authenticationOverride: nil, userProfileReadOverride: nil
        )
        let suite = "SessionProfileRepositoryGate-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "shadow_write_enabled")
        let orgID = UUID()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let injected = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("injected")),
            userDefaults: defaults, environment: [:],
            repositorySetOverride: repositories,
            backendBootstrapPlanner: ForcedUnavailableBootstrapPlanner(),
            disableCloudBackupForTests: true
        )
        defer { injected.shutdown() }
        injected._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID, clientConfigured: false
        )
        XCTAssertTrue(injected._debugCaptureProfileSessionWritePathAvailableForTests(orgID: orgID))
        XCTAssertTrue(injected._debugQueuedPropertyWritePathAvailableForTests(orgID: orgID))
        XCTAssertTrue(injected._debugQueuedSessionWritePathAvailableForTests(orgID: orgID))
        XCTAssertTrue(injected._debugCaptureProfileBackfillPathAvailableForTests(
            orgID: orgID, includeSessions: false
        ))
        XCTAssertTrue(injected._debugCaptureProfileBackfillPathAvailableForTests(
            orgID: orgID, includeSessions: true
        ))

        let missing = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("missing")),
            userDefaults: defaults, environment: [:],
            backendBootstrapPlanner: ForcedUnavailableBootstrapPlanner(),
            disableCloudBackupForTests: true
        )
        defer { missing.shutdown() }
        missing._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID, clientConfigured: false
        )
        XCTAssertFalse(missing._debugCaptureProfileSessionWritePathAvailableForTests(orgID: orgID))
        XCTAssertFalse(missing._debugQueuedPropertyWritePathAvailableForTests(orgID: orgID))
        XCTAssertFalse(missing._debugQueuedSessionWritePathAvailableForTests(orgID: orgID))
        XCTAssertFalse(missing._debugCaptureProfileBackfillPathAvailableForTests(
            orgID: orgID, includeSessions: false
        ))
        XCTAssertFalse(missing._debugCaptureProfileBackfillPathAvailableForTests(
            orgID: orgID, includeSessions: true
        ))
    }

    func testCompositionSharesSwappedDependenciesAndAppConsumesWholeSet() async throws {
        let client = SupabaseClient(
            supabaseURL: URL(string: "https://crcylkfymmbtlmnomjwd.supabase.co")!,
            supabaseKey: "test-anon-key"
        )
        let configuration = SupabaseRuntimeConfiguration(
            url: URL(string: "https://crcylkfymmbtlmnomjwd.supabase.co"),
            anonKey: "test-anon-key"
        )
        let authentication = FakeAuthenticationRepository()
        let profiles = ComposedProfileReader()
        var repositories = SupabaseRepositoryComposition.make(
            client: client, configuration: configuration,
            authenticationOverride: authentication, userProfileReadOverride: profiles
        )
        let media = try XCTUnwrap(repositories.mediaTransfer as? SupabaseMediaTransferRepository)
        let organization = try XCTUnwrap(repositories.organizationAccess as? SupabaseOrganizationAccessRepository)
        XCTAssertTrue((media.authentication as? FakeAuthenticationRepository) === authentication)
        XCTAssertTrue((organization.profiles as? ComposedProfileReader) === profiles)

        let organizationID = UUID()
        let activity = ComposedActivityReader(organizationID: organizationID)
        repositories.activityEvent = activity
        let suite = "RepositoryCompositionTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(false, forKey: "supabase_enabled")
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            repositorySetOverride: repositories, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        app._debugSetSyncDeltaEnvironmentForTests(
            activeOrganizationID: organizationID, clientConfigured: false
        )
        XCTAssertTrue(app._debugOperationalMediaUploadAdaptersAvailableForTests())

        let feed = try await app.fetchActivityFeed(orgID: organizationID)
        XCTAssertEqual(feed.map(\.eventType), ["member.invited"])
        XCTAssertEqual(activity.reads, 1)
    }
}
