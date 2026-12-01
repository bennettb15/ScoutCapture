import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeFieldResolutionPolicyRepository: FieldResolutionPolicyRepository {
    enum Failure: Error { case offline }
    private(set) var requestedIDs: [UUID] = []
    var value: Bool?
    var isOffline = false

    func requiresReview(organizationID: UUID) async throws -> Bool? {
        requestedIDs.append(organizationID)
        if isOffline { throw Failure.offline }
        return value
    }
}

@MainActor
final class FieldResolutionPolicyRepositoryTests: XCTestCase {
    func testInjectedPolicyReaderCachesServerValueAndRetainsItOnFailure() async throws {
        let organizationID = UUID()
        let repository = FakeFieldResolutionPolicyRepository()
        repository.value = false
        let suite = "FieldResolutionPolicyRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: "supabase_enabled")
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            fieldResolutionPolicyRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: organizationID, clientConfigured: true,
            authenticatedUserID: UUID()
        )

        XCTAssertTrue(app.requiresAuthentication)
        await app._debugRefreshFieldResolutionReviewPolicyForTests(organizationID: organizationID)
        XCTAssertEqual(repository.requestedIDs, [organizationID])
        XCTAssertFalse(FieldResolutionReviewPolicy.requiresReview(
            organizationID: organizationID, defaults: defaults
        ))

        repository.isOffline = true
        await app._debugRefreshFieldResolutionReviewPolicyForTests(organizationID: organizationID)
        XCTAssertFalse(FieldResolutionReviewPolicy.requiresReview(
            organizationID: organizationID, defaults: defaults
        ))
    }
}
