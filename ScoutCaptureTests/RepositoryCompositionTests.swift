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
final class RepositoryCompositionTests: XCTestCase {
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

        let feed = try await app.fetchActivityFeed(orgID: organizationID)
        XCTAssertEqual(feed.map(\.eventType), ["member.invited"])
        XCTAssertEqual(activity.reads, 1)
    }
}
