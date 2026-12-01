import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeUserProfileReadRepository: UserProfileReadRepository {
    private(set) var requestedIDs: [[UUID]] = []
    var records: [UserProfileReadRecord] = []

    func profiles(userIDs: [UUID]) async throws -> [UserProfileReadRecord] {
        requestedIDs.append(userIDs)
        return records
    }
}

@MainActor
final class UserProfileReadRepositoryTests: XCTestCase {
    func testInjectedProfileReaderSuppliesOwnerLabelWithoutSupabase() async throws {
        let userID = UUID()
        let fake = FakeUserProfileReadRepository()
        fake.records = [UserProfileReadRecord(id: userID, email: "owner@example.com", fullName: "Owner")]
        let suite = "UserProfileReadRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:], userProfileReadRepository: fake,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let description = await app._debugOwnerDescriptionForTests(userID: userID)
        XCTAssertEqual(description, "owner@example.com")
        XCTAssertEqual(fake.requestedIDs, [[userID]])
    }
}
